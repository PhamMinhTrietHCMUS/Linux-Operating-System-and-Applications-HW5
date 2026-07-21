# Bộ công cụ Tự động hóa `web01-ops` (Tuần 5)

Bộ công cụ này cung cấp giải pháp giám sát tự động, kiểm tra sức khỏe hệ thống, sao lưu dữ liệu dạng nén kèm checksum kiểm tra độ toàn vẹn, bắt lỗi tự động (trap) và lập lịch chạy tự động bằng `cron` cho máy ảo Ubuntu Server `web01`.

---

## 📁 Cấu trúc Thư mục Nộp bài

```text
web01-ops/
├── health-check.sh           # Task 1: Script giám sát sức khỏe & gửi cảnh báo
├── backup.sh                 # Task 2 & 3: Script sao lưu, checksum manifest, xoay vòng & bẫy lỗi ERR
├── restore-test.sh           # Task 2: Script kiểm tra khôi phục & xác minh manifest checksum
├── cron/
│   └── web01-crontab         # Task 4: File cấu hình crontab (khai báo PATH & đường dẫn tuyệt đối)
├── examples/
│   ├── monitoring.env.example # File cấu hình mẫu cho giám sát (/etc/monitoring.env)
│   └── backup.env.example     # File cấu hình mẫu cho sao lưu (/etc/backup.env)
├── images/                   # THƯ MỤC CHỨA 9 ẢNH CHỤP MINH CHỨNG
│   ├── 01_healthy_run.png
│   ├── 02_triggered_alert.png
│   ├── 03_backup_success.png
│   ├── 04_restore_test.png
│   ├── 05_backup_failure_trap.png
│   ├── 06_err_trap_alert.png
│   ├── 07_shellcheck_clean.png
│   ├── 08_crontab_listing.png
│   └── 09_cron_log_excerpt.png
├── README.md                 # Hướng dẫn chi tiết (File này)
└── REPORT.md                 # Báo cáo nộp bài kèm các minh chứng kết quả
```

---

## 🚀 Hướng dẫn Cài đặt Môi trường (Máy ảo Ubuntu)

Thực hiện lần lượt các lệnh sau trên Terminal máy ảo **Ubuntu**:

### Bước 1: Tạo dữ liệu thử nghiệm & Chạy Web endpoint
```bash
# 1. Tạo thư mục chứa dữ liệu quan trọng
mkdir -p ~/web01-data
echo "hello from web01" > ~/web01-data/index.html
echo "important file 1" > ~/web01-data/file1.txt
echo "important file 2" > ~/web01-data/file2.txt

# 2. Khởi chạy Web Server Python ở cổng 8080 (chạy ngầm)
cd ~/web01-data && python3 -m http.server 8080 &
```

### Bước 2: Cấu hình các file môi trường hệ thống (`/etc/*.env`)
```bash
# 1. Thư mục lưu trữ bản backup
sudo mkdir -p /srv/backup-target
sudo chown -R $USER:$USER /srv/backup-target

# 2. Copy các file cấu hình mẫu vào /etc/
sudo cp ~/web01-ops/examples/monitoring.env.example /etc/monitoring.env
sudo cp ~/web01-ops/examples/backup.env.example /etc/backup.env

# 3. Phân quyền bảo mật (owner root, mode 644 để user triet đọc được)
sudo chown root:root /etc/monitoring.env /etc/backup.env
sudo chmod 644 /etc/monitoring.env /etc/backup.env

# 4. Phân quyền thực thi cho các script
cd ~/web01-ops
chmod +x health-check.sh backup.sh restore-test.sh
```

---

## ▶️ How to Run

### Task 1 — Health Check
```bash
./health-check.sh
```
Runs silently on a healthy host (exit 0). Sends an alert when a threshold is breached.

### Task 2 — Backup
```bash
./backup.sh
```
Creates a timestamped `.tar.gz` archive at `$DEST`, includes `manifest.txt`, and rotates old copies.

### Task 2 — Restore Test
```bash
./restore-test.sh
```
Extracts the latest archive to a temporary directory and verifies all checksums against `manifest.txt`.

### Task 4 — Install Cron Schedule
```bash
mkdir -p ~/logs
crontab cron/web01-crontab
crontab -l
```
Schedules `health-check.sh` every 5 minutes and `backup.sh` daily at 02:00.

