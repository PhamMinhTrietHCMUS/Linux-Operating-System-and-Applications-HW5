# web01-ops — Bash Automation Toolkit

A small operations toolkit for a Linux host (`web01`). Provides automated health monitoring with email alerting, rotating backups with checksum-verified restore, precise error trapping, and cron-based scheduling.

---

## Project Structure

```text
web01-ops/
├── health-check.sh           # Task 1: Health monitoring script with email alert
├── backup.sh                 # Task 2 & 3: Backup with manifest, rotation, and ERR trap
├── restore-test.sh           # Task 2: Archive restore test with manifest verification
├── cron/
│   └── web01-crontab         # Task 4: Crontab file with explicit PATH and schedules
├── examples/
│   ├── monitoring.env.example # Config template for /etc/monitoring.env
│   └── backup.env.example     # Config template for /etc/backup.env
├── images/                   # Evidence screenshots for submission
└── REPORT.md                 # Assignment report with acceptance-criterion evidence
```

---

## Setup (Ubuntu Server 22.04)

### Step 1 — Create test data and start the web endpoint
```bash
mkdir -p ~/web01-data
echo "hello from web01" > ~/web01-data/index.html
echo "important file 1" > ~/web01-data/file1.txt
echo "important file 2" > ~/web01-data/file2.txt
cd ~/web01-data && python3 -m http.server 8080 &
```

### Step 2 — Create backup destination and install config files
```bash
# Create backup target directory
sudo mkdir -p /srv/backup-target
sudo chown -R $USER:$USER /srv/backup-target

# Copy example configs into /etc/
sudo cp ~/web01-ops/examples/monitoring.env.example /etc/monitoring.env
sudo cp ~/web01-ops/examples/backup.env.example /etc/backup.env
sudo chown root:root /etc/monitoring.env /etc/backup.env
sudo chmod 644 /etc/monitoring.env /etc/backup.env

# Make scripts executable
cd ~/web01-ops
chmod +x health-check.sh backup.sh restore-test.sh
```

---

## How to Run

### Task 1 — Health Check
```bash
./health-check.sh
```
Runs silently on a healthy host (exit 0). Sends one aggregated alert when a threshold is breached.

### Task 2 — Backup
```bash
./backup.sh
```
Creates a timestamped `.tar.gz` archive at `$DEST`, includes a `manifest.txt` checksum file, and rotates archives older than `$RETAIN_DAYS`.

### Task 2 — Restore Test
```bash
./restore-test.sh
```
Extracts the latest archive to a throwaway temporary directory and verifies all file checksums against `manifest.txt`.

### Task 4 — Install Cron Schedule
```bash
mkdir -p ~/logs
crontab cron/web01-crontab
crontab -l
```
Schedules `health-check.sh` every 5 minutes and `backup.sh` daily at 02:00. Output is logged to `~/logs/`.
