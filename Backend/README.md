# Máy chủ Trọ Hà Nội — MySQL

Backend dùng **MySQL Community 8.4**, Flask, Waitress và PyMySQL. Tất cả dữ liệu hoạt động được đọc/ghi vào MySQL; không có chế độ tự chuyển về SQLite khi mất kết nối.

Backend cũng phục vụ web quản trị và quản lý trọ tại `http://127.0.0.1:8000/web/`.
Chạy `scripts\start-web.cmd` từ thư mục gốc để sử dụng.
Chi tiết chức năng và phân quyền: [Frontend/Web/README.md](../Frontend/Web/README.md).

## Chạy trên máy hiện tại

Trong `C:\Users\ADMIN\DACN`, chạy:

```bat
scripts\start-local.cmd
```

Lệnh tự khởi động bản MySQL cục bộ nếu cần, rồi chạy API tại `http://127.0.0.1:8000`. Giữ terminal API mở. MySQL chạy nền, chỉ lắng nghe loopback `127.0.0.1:3306`.

Sau đó mở máy ảo và chạy `flutter run` trong thu muc `Frontend` ở terminal khác. API trong Android Emulator vẫn là `http://10.0.2.2:8000`; việc đổi database không làm đổi địa chỉ này.

Có thể chạy từng bước:

```bat
Backend\.venv\Scripts\python Backend\ensure_mysql.py
Backend\.venv\Scripts\python Backend\app.py serve
```

Để điện thoại khác cùng Wi-Fi dùng chung API:

```bat
powershell -ExecutionPolicy Bypass -File scripts\start-server.ps1 -BindAddress 0.0.0.0
```

Trên điện thoại đặt URL API là `http://<IPv4-máy-tính>:8000`, cho phép TCP 8000 trong Windows Firewall trên mạng Private nếu cần. Không mở cổng MySQL 3306 ra ngoài; điện thoại gọi Flask, không kết nối trực tiếp MySQL.

## Kết nối MySQL Workbench / phpMyAdmin

| Trường | Giá trị trên máy hiện tại |
| --- | --- |
| Host | `127.0.0.1` |
| Port | `3306` |
| Database / Schema | `tro_hanoi` |
| User ứng dụng | `tro_app` |
| Password | Giá trị `MYSQL_PASSWORD` trong `Backend/.env` |

Trong Workbench tạo kết nối **Standard TCP/IP**, nhập các giá trị trên rồi Test Connection. Nếu dùng phpMyAdmin, cấu hình máy chủ `127.0.0.1:3306` và đăng nhập bằng cùng tài khoản. Workbench/phpMyAdmin chưa được cài tự động.

Tài khoản MySQL khác với tài khoản đăng nhập ứng dụng. `admin@demo.trohanoi.test` là admin của app, không phải tài khoản MySQL.

Mật khẩu MySQL đã được tạo ngẫu nhiên và lưu trong các file cục bộ bị loại khỏi Git:

- `Backend/.env`: tài khoản ứng dụng và tài khoản dành riêng cho kiểm thử.
- `Database/data/mysql-admin.json`: thông tin quản trị MySQL cục bộ để bạn quản lý instance nếu cần.
- `Database/data/mysql.ini`: cấu hình instance.
- `Database/data/mysql/`: dữ liệu MySQL đang hoạt động; không xóa thư mục này.

## Dữ liệu demo đã nạp

Demo tòa nhà được nạp riêng **sau** demo tài khoản bằng:

```bat
Backend\.venv\Scripts\python Backend\demo_buildings.py
```

Thêm 6 tòa, 48 phòng theo tầng, 18 lượt thuê, 36 người ở, 36 hóa đơn, 18 phiếu thu,
12 đánh giá và 6 lịch hẹn. Chủ Minh sở hữu 4 tòa, chủ Lan 2 tòa. Chạy lại không nhân bản,
không ghi đè chỉnh sửa hoặc mật khẩu. Không có QR ngân hàng thật được tạo trong bộ demo.
Hai bảng `buildings`, `building_rooms` được tạo tự động khi khởi động; các phòng cũ vẫn hoạt động.

Demo thuê và hóa đơn dành cho tab Hóa đơn trên app được nạp riêng bằng:

```bat
Backend\.venv\Scripts\python Backend\demo_rentals.py
```

Thêm 2 phòng demo riêng, 2 lượt thuê, 3 người ở, 6 hóa đơn và 4 phiếu thu. Mỗi tài khoản sinh viên/người lao động
có 3 hóa đơn của riêng mình, với các trạng thái khác nhau. Bộ demo có nhãn rõ ràng, không phải yêu cầu thanh toán thật;
chạy lại không ghi đè các chỉnh sửa hoặc đặt lại mật khẩu tài khoản.

Mật khẩu cho **5 tài khoản demo**: `DemoTro@2026!`

| Vai trò | Email |
| --- | --- |
| Quản trị viên | `admin@demo.trohanoi.test` |
| Chủ trọ Minh | `chutro1@demo.trohanoi.test` |
| Chủ trọ Lan | `chutro2@demo.trohanoi.test` |
| Sinh viên An | `sinhvien@demo.trohanoi.test` |
| Người lao động Bình | `nguoilaodong@demo.trohanoi.test` |

Bộ demo có **12 phòng** tại 12 khu vực Hà Nội: 8 tin đã duyệt (7 còn phòng, 1 đã thuê), 2 chờ duyệt, 1 bị từ chối và 1 bị ẩn. Ngoài ra có **8 đánh giá** (1 bị ẩn), **4 lịch hẹn**, **4 yêu thích** và **2 báo cáo**. Chủ trọ được chia quyền sở hữu riêng. Tin, nhận xét và tên tài khoản đều có nhãn demo; không có số điện thoại người thật. Lịch hẹn được tính tương đối với ngày nạp dữ liệu lần đầu.

```bat
Backend\.venv\Scripts\python Backend\demo_data.py
```

Lệnh dùng ID ổn định và giao dịch: chạy lại không tạo trùng, không đặt lại mật khẩu hoặc ghi đè tin đã chỉnh sửa. Nếu email demo trùng một tài khoản khác, lệnh dừng và rollback thay vì đổi quyền tài khoản đó. Dữ liệu demo cho phép thử lịch hẹn/đánh giá như tin thường, nhưng được đánh dấu là giả lập.

Các tài khoản có mật khẩu demo công khai chỉ dùng để phát triển. Trước khi đưa API ra Internet, khóa/xóa các tài khoản demo hoặc đổi mật khẩu và xử lý dữ liệu demo. Tài khoản cũ của bạn được giữ nguyên sau chuyển đổi, không đổi mật khẩu.

## Chuyển dữ liệu từ SQLite

Việc chuyển trên máy này đã hoàn tất, giữ nguyên 2 tài khoản cũ cùng phiên đăng nhập và nhật ký. Bản sao được lưu trong `Database/data/backups/`. `Database/data/tro.sqlite3` chỉ còn là dữ liệu cũ để đối chiếu, **không còn được API sử dụng**.

Trên máy khác, trước khi nhập dữ liệu cần dừng API cũ, chuẩn bị database MySQL trống và thực hiện **trước khi thêm demo**:

```bat
Backend\.venv\Scripts\python Backend\migrate_sqlite.py Database\data\tro.sqlite3
Backend\.venv\Scripts\python Backend\demo_data.py
```

Migration mở nguồn SQLite chỉ đọc, tạo snapshot nhất quán, chép dữ liệu trong một giao dịch MySQL, đối chiếu số bản ghi và đánh dấu đã chuyển. Khi lỗi, phần dữ liệu nhập bị rollback. Không ghi đè database MySQL đã có dữ liệu. Chạy lại sau khi đã chuyển sẽ báo `already_imported`, không nhập thêm bản sao.

`Database/legacy_sqlite_schema.sql` và import `sqlite3` chỉ còn trong công cụ chuyển dữ liệu/fixture kiểm thử migration. Runtime API, demo và các kiểm thử chức năng API sử dụng MySQL thật.

## Thiết lập MySQL có sẵn trên máy khác

Yêu cầu MySQL 8.0.16+ (đã kiểm tra 8.4.13), Python 3.11+.

1. Tạo database `tro_hanoi` với charset `utf8mb4`, collation `utf8mb4_unicode_ci`.
2. Tạo tài khoản riêng cho ứng dụng với mật khẩu mạnh, cấp `SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, REFERENCES` trên `tro_hanoi.*`.
3. Sao chép `Backend/.env.example` thành `Backend/.env` và điền host, port, database, user, password.
4. Cài dependencies và chạy API:

```bat
python -m venv Backend\.venv
Backend\.venv\Scripts\python -m pip install -r Backend\requirements.txt
Backend\.venv\Scripts\python Backend\app.py serve
```

API khởi tạo các bảng còn thiếu bằng `Database/schema.sql`. Không lưu mật khẩu thật trong mã nguồn hay Git. Kết nối MySQL từ xa có thể cấu hình `MYSQL_SSL_CA` để xác minh TLS.

## Tài khoản admin riêng

```bat
Backend\.venv\Scripts\python Backend\app.py create-admin
```

Nhập email, tên và mật khẩu tối thiểu 10 ký tự. Lệnh không ghi đè tài khoản tồn tại. Đăng ký trong app chỉ cho người tìm trọ/chủ trọ. Quyền sửa tin, đánh giá, lịch hẹn, kiểm duyệt và khóa người dùng vẫn được kiểm tra phía máy chủ.

## Kiểm thử

```bat
Backend\.venv\Scripts\python -m unittest discover -s Backend -p test_*.py -v
cd Frontend
flutter analyze
flutter test
```

Kiểm thử tạo database MySQL riêng có tên ngẫu nhiên `tro_test_*`, xóa đúng database đó sau mỗi test. Sử dụng `MYSQL_TEST_USER`/`MYSQL_TEST_PASSWORD`, đã cấu hình trên máy này. Trên máy khác cần cấp tài khoản kiểm thử quyền tạo/xóa các database `tro_test_*`; không dùng database thật cho test.

## Vận hành

- API `/health` kiểm tra MySQL và trả `{ "status": "ok", "database": "mysql" }`.
- Giao dịch InnoDB, khóa hàng khi đặt lịch/báo cáo và unique keys ngăn trùng dữ liệu. Mật khẩu ứng dụng dùng scrypt; server chỉ giữ hash token phiên.
- Đổi mật khẩu/khóa tài khoản thu hồi phiên; phiên có hạn 7 ngày.
- Sao lưu MySQL bằng công cụ dump/backup của MySQL; không sao chép thư mục dữ liệu đang chạy như một file SQLite.
- Khi phát hành, dùng reverse proxy HTTPS cho Flask, signing riêng cho app và tài khoản DB có quyền phù hợp. Chưa triển khai hosting công khai.
- Hợp đồng API dành cho Flutter giữ nguyên: xem [API.md](API.md).
