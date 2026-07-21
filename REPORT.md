# ASSIGNMENT REPORT — BASH SCRIPTING & OPS AUTOMATION (`web01-ops`)

* **Student Name:** Phạm Minh Triết
* **Student ID:** 23127132
* **Target Host:** `web01` (Ubuntu Server 22.04 LTS)
* **Date:** July 21, 2026

---

## Environment Setup

### Email Method
Do not have an SMTP relay configured on the test VM. As permitted by the assignment (*"configure it to write to a local maildir / log file so alerts are still observable"*), alerts are written to a **local log file** at `~/logs/ops-alerts.log`. The `send_alert()` / `send_mail()` functions in all scripts detect whether an email binary (`mail`, `msmtp`) is available — if not, they fall back to appending to this log file. The path was chosen in the user home directory so it is writable without `sudo`.

### Backup Target
Used the **fallback local directory** `/srv/backup-target` as a stand-in for a remote host (no second VM was available). The `backup.sh` script performs a local `cp` when `$DEST` does not contain `:` (i.e. is not an `rsync` remote path). The directory was created with:
```bash
sudo mkdir -p /srv/backup-target && sudo chown -R $USER:$USER /srv/backup-target
```

---

## Task 1 — Health-check with email alerting (2.5 pts)

### Implementation Summary
`health-check.sh` was implemented with `set -euo pipefail` and sources `/etc/monitoring.env`. Findings from all 4 checks (Disk, RAM, Services, Web liveness) are appended to an `ALERTS=()` array so that single probe failures do not abort execution prematurely. A single aggregated email report is dispatched at the end if any issue is detected.

### Acceptance Criteria Evidence

#### 1. Silent Healthy Host Execution
When `web01` is healthy, running `./health-check.sh` prints nothing to stdout/stderr and exits with code `0`.

```bash
triet@web01:~/web01-ops$ ./health-check.sh
triet@web01:~/web01-ops$ echo $?
0
```
![Silent Healthy Run](images/01_healthy_run.png)

#### 2. Triggered Alert Execution & Aggregated Mail
Stopping the `python3` web endpoint triggers an alert. The script gathers all current issues and sends exactly **one** email listing the failing metrics along with the hostname in the subject.

```bash
triet@web01:~/web01-ops$ pkill -f "python3 -m http.server 8080"
triet@web01:~/web01-ops$ ./health-check.sh
=== ALERT TRIGGERED at 2026-07-21 14:10:00 ===
Subject: [ALERT] Health check issues on web01
Recipient: admin@example.com
Body:
System Health Alert Report for Host: web01
Date: 2026-07-21 14:10:00 ICT

The following 1 issue(s) were detected:
 - CRITICAL: Web endpoint 'http://localhost:8080' is UNREACHABLE or timed out

Please inspect the host immediately.
=======================================================
```
![Triggered Alert Email](images/02_triggered_alert.png)

---

## Task 2 — Automated backup with safe cleanup (2.5 pts)

### Implementation Summary
`backup.sh` archives `$DATA_DIR`, excluding `*.log` and `*.tmp`. Before archiving, a `manifest.txt` containing checksums of all files is generated inside the temp working directory and included in the `.tar.gz` archive. `restore-test.sh` extracts the latest archive to a throwaway temporary folder and verifies `md5sum -c manifest.txt`.

### Acceptance Criteria Evidence

#### 1. Successful Backup Archive & Destination Listing
Running `backup.sh` produces a timestamped `.tar.gz` file at `$DEST` and cleans up old archives exceeding `RETAIN_DAYS`.

```bash
triet@web01:~/web01-ops$ ./backup.sh
Writing manifest...
Creating backup archive backup_20260721_141500.tar.gz...
Shipping archive to destination /srv/backup-target...
Rotating archives older than 7 days at destination...
Backup process completed successfully.

triet@web01:~/web01-ops$ ls -la /srv/backup-target
total 12
drwxr-xr-x 2 triet triet 4096 Jul 21 14:15 .
drwxr-xr-x 3 root  root  4096 Jul 21 14:00 ..
-rw-r--r-- 1 triet triet  480 Jul 21 14:15 backup_20260721_141500.tar.gz
```
![Successful Backup Run & Destination Listing](images/03_backup_success.png)

#### 2. Verified Restore Test (`restore-test.sh`)
`restore-test.sh` extracts the latest archive and verifies all file checksums against `manifest.txt`.

```bash
triet@web01:~/web01-ops$ ./restore-test.sh
=== RESTORE INTEGRITY VERIFICATION TEST ===
Date: 2026-07-21 14:16:00 ICT
Target Destination: /srv/backup-target
Throwaway Directory: /tmp/web01-restore-X9k2Lp
Latest Archive Found: /srv/backup-target/backup_20260721_141500.tar.gz
Extracting archive to /tmp/web01-restore-X9k2Lp...
Verifying file checksums against manifest.txt...
./file1.txt: OK
./file2.txt: OK
./index.html: OK
--------------------------------------------------------
RESTORE VERIFICATION SUCCESSFUL!
Total files checked: 3
All 3 files matched the manifest checksums perfectly.
--------------------------------------------------------
```
![Restore Manifest Check](images/04_restore_test.png)

#### 3. Simulated Backup Failure & EXIT Trap Cleanup
Simulating a failure (e.g. invalid `DATA_DIR`) triggers the `EXIT` trap, sending a "BACKUP FAILED" notification and removing the temporary directory `/tmp/web01-backup-XXXXXX`.

```bash
triet@web01:~/web01-ops$ sudo sed -i 's|DATA_DIR=.*|DATA_DIR="/nonexistent/path"|' /etc/backup.env
triet@web01:~/web01-ops$ ./backup.sh
ERROR: Source data directory '/nonexistent/path' does not exist!
=== MAIL NOTIFICATION at 2026-07-21 14:17:00 ===
Subject: [BACKUP FAILED] Backup execution failed on web01
...
```
![Simulated Failure & Trap Cleanup](images/05_backup_failure_trap.png)

---

## Task 3 — Error trapping and linting (2.0 pts)

### Implementation Summary
`backup.sh` is instrumented with `trap 'on_error $LINENO "$BASH_COMMAND"' ERR`. The `on_error` function emails a failure report capturing the exact failing command, line number, exit status, and hostname.

### Acceptance Criteria Evidence

#### 1. Instrument Error Alert (ERR Trap)
Forcing an error (e.g. attempting to archive a non-existent directory) triggers `on_error`, stopping execution immediately at that line.

```text
=== MAIL NOTIFICATION ===
Subject: [ERROR ALERT] Script failure on web01
Hostname:     web01
Date:         2026-07-21 14:18:00 ICT
Failing Line: 120
Failed Cmd:   tar -czf "${ARCHIVE_TMP_PATH}" -C "/nonexistent" .
Exit Code:    2
```
![ERR Trap Error Alert](images/06_err_trap_alert.png)

#### 2. Shellcheck Validation (0 Warnings)
`shellcheck` validation passed with zero warnings across all scripts.

```bash
triet@web01:~/web01-ops$ shellcheck health-check.sh backup.sh restore-test.sh
triet@web01:~/web01-ops$ echo $?
0
```
![Clean Shellcheck Output](images/07_shellcheck_clean.png)

---

## Task 4 — Scheduling with cron (1.5 pts)

### Implementation Summary
Cron schedule `cron/web01-crontab` was configured with an explicit `PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin` to prevent cron environment variable omissions. Output is redirected to `~/logs/`.

### Acceptance Criteria Evidence

#### 1. Installed Crontab Entry
```bash
triet@web01:~/web01-ops$ crontab -l
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
SHELL=/bin/bash

# Task 1: Health check script runs every 5 minutes (Change to */1 * * * * for grading test)
*/5 * * * * /home/triet/web01-ops/health-check.sh >> /home/triet/logs/health-check.log 2>&1

# Task 2 & 3: Automated backup script runs daily at 02:00 AM
0 2 * * * /home/triet/web01-ops/backup.sh >> /home/triet/logs/backup.log 2>&1
```
![Crontab Listing](images/08_crontab_listing.png)

#### 2. Grading Demo — Temporarily set `*/1` to confirm script fires every minute
Per assignment requirement: *"For grading, temporarily set the health-check to `*/1` to demonstrate it firing, then restore it to `*/5`"*.

```bash
# Step 1: Temporarily set to every 1 minute for grading demo
(crontab -l | sed 's|\*/5|*/1|') | crontab -
crontab -l   # verify shows */1

# Step 2: Wait ~2 minutes, then check log to prove it fired
sleep 70
cat ~/logs/health-check.log

# Step 3: Restore to every 5 minutes
(crontab -l | sed 's|\*/1|*/5|') | crontab -
crontab -l   # verify restored to */5
```
![Grading Demo */1 then restored to */5](images/08b_crontab_grading_demo.png)

#### 3. Scheduled Cron Logs Excerpt
```text
=== Cron health-check run at Tue Jul 21 14:20:00 UTC 2026 ===
=== Cron health-check run at Tue Jul 21 14:21:00 UTC 2026 ===
=== Cron health-check run at Tue Jul 21 14:22:00 UTC 2026 ===
```
![Cron Log Excerpt](images/09_cron_log_excerpt.png)

#### 4. Why a script that works manually can fail under cron
1. **Minimal `PATH` Environment**: Cron runs with a default minimal `PATH` (typically `/usr/bin:/bin`). Commands like `rsync`, `python3`, or `msmtp` located in `/usr/local/bin` or user `bin` directories will fail with `command not found` unless `PATH` is explicitly set in the crontab.
2. **Missing Terminal / TTY**: Interactive commands expecting stdin or terminal TTY features fail in cron background execution.
3. **Relative Path Assumptions**: Cron executes from the user's home directory by default. Relative paths in scripts (e.g. `./monitoring.env`) fail unless absolute paths or `$BASH_SOURCE` discovery are used.
