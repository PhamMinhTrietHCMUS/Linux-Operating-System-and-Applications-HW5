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

## 📸 HƯỚNG DẪN CHỤP 9 ẢNH MINH CHỨNG NỘP BÀI

Bạn chạy các lệnh dưới đây trên máy ảo Ubuntu, chụp lại màn hình và lưu ảnh vào thư mục `web01-ops/images/` đúng với tên file được chỉ định:

### 1. Ảnh 1: `images/01_healthy_run.png` (Task 1 - Chạy yên lặng khi khỏe mạnh)
*   **Lệnh chạy:**
    ```bash
    ./health-check.sh
    echo $?
    ```
*   **Nội dung ảnh cần chụp:** Terminal không in ra bất kỳ lỗi/cảnh báo nào, lệnh `echo $?` bên dưới trả về kết quả là `0`.

### 2. Ảnh 2: `images/02_triggered_alert.png` (Task 1 - Gửi mail cảnh báo khi có sự cố)
*   **Lệnh chạy:**
    ```bash
    pkill -f "python3 -m http.server 8080"
    ./health-check.sh
    ```
*   **Nội dung ảnh cần chụp:** Terminal (hoặc file log/hộp thư) hiển thị **đúng 1 thông báo/mail cảnh báo** ghi rõ host `web01` và lỗi Web endpoint `http://localhost:8080` bị unreachable.
*   *Bật lại web server sau khi chụp:* `cd ~/web01-data && python3 -m http.server 8080 &`

### 3. Ảnh 3: `images/03_backup_success.png` (Task 2 - Sao lưu thành công & Thư mục đích)
*   **Lệnh chạy:**
    ```bash
    ./backup.sh
    ls -la /srv/backup-target
    ```
*   **Nội dung ảnh cần chụp:** Kết quả chạy `backup.sh` báo sao lưu thành công và câu lệnh `ls -la` bên dưới cho thấy file `backup_YYYYMMDD_HHMMSS.tar.gz` được tạo trong `/srv/backup-target`.

### 4. Ảnh 4: `images/04_restore_test.png` (Task 2 Req 7 - Kiểm tra khôi phục & Manifest)
*   **Lệnh chạy:**
    ```bash
    ./restore-test.sh
    ```
*   **Nội dung ảnh cần chụp:** Kết quả giải nén vào thư mục tạm `/tmp` và dòng kiểm tra `md5sum -c manifest.txt` trả về chữ **OK** cho tất cả các file.

### 5. Ảnh 5: `images/05_backup_failure_trap.png` (Task 2 - Bẫy lỗi EXIT Trap dọn dẹp)
*   **Lệnh chạy:**
    ```bash
    # Đổi tạm thư mục dữ liệu sang đường dẫn không tồn tại
    sudo sed -i 's|DATA_DIR=.*|DATA_DIR="/duong_dan_sai"|' /etc/backup.env
    ./backup.sh
    ```
*   **Nội dung ảnh cần chụp:** Màn hình báo lỗi, bẫy `trap cleanup EXIT` kích hoạt gửi mail `[BACKUP FAILED]` và dọn dẹp thư mục tạm `/tmp/web01-backup-XXXXXX`.
*   *Phục hồi cấu hình:* `sudo sed -i "s|DATA_DIR=.*|DATA_DIR=\"/home/$USER/web01-data\"|" /etc/backup.env`

### 6. Ảnh 6: `images/06_err_trap_alert.png` (Task 3 - Bẫy lỗi ERR Trap)
*   **Lệnh chạy:** Cố tình thêm 1 lệnh lỗi vào script (hoặc lỗi khi tạo file).
*   **Nội dung ảnh cần chụp:** Bẫy `ERR trap` dừng script ngay lập tức tại đúng dòng lỗi, in ra thông tin: `Hostname`, `Failing Line`, `Failed Cmd`, `Exit Code`.

### 7. Ảnh 7: `images/07_shellcheck_clean.png` (Task 3 - Shellcheck sạch sẽ)
*   **Lệnh chạy:**
    ```bash
    shellcheck health-check.sh backup.sh restore-test.sh
    ```
*   **Nội dung ảnh cần chụp:** Terminal không báo bất kỳ cảnh báo/lỗi cú pháp nào (hoặc ảnh kết quả từ trang web `shellcheck.net`).

### 8. Ảnh 8: `images/08_crontab_listing.png` (Task 4 - Danh sách Crontab)
*   **Lệnh chạy:**
    ```bash
    mkdir -p ~/logs
    crontab cron/web01-crontab
    crontab -l
    ```
*   **Nội dung ảnh cần chụp:** Kết quả `crontab -l` hiển thị dòng `PATH=` và 2 dòng đặt lịch cho `health-check.sh` (`*/5 * * * *`) và `backup.sh` (`0 2 * * *`).

### 9. Ảnh 9: `images/09_cron_log_excerpt.png` (Task 4 - Log chạy tự động)
*   **Lệnh chạy:**
    ```bash
    cat ~/logs/health-check.log
    ```
*   **Nội dung ảnh cần chụp:** Các dòng log ghi lại thời gian cron tự động kích hoạt script theo chu kỳ.

---

## 📦 ĐÓNG GÓI BÀI NỘP

Sau khi chụp đủ 9 ảnh và lưu vào thư mục `web01-ops/images/`, bạn đứng ở thư mục cha và chạy lệnh nén file zip:

```bash
zip -r web01-ops.zip web01-ops/
```

File **`web01-ops.zip`** chính là file cuối cùng bạn dùng để nộp bài!
