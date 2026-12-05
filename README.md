# Trọ Hà Nội — Android & iPhone

## Bản online dùng cho đồ án

- Web quản trị: https://tro-ha-noi.onrender.com/web/admin/
- Web chủ trọ: https://tro-ha-noi.onrender.com/web/landlord/
- API: https://tro-ha-noi.onrender.com (`/health` kiểm tra kết nối TiDB).

Chủ trọ có mục **Tòa nhà & phòng**: thêm tòa, tạo/gắn phòng theo tầng và số phòng,
xem phòng trống/đang thuê/tạm ngừng. Bộ demo bổ sung nằm trong `Backend/demo_buildings.py`
(6 tòa, 48 phòng, người ở và hóa đơn); xem hướng dẫn trong `Frontend/Web/README.md`.

Backend chạy trên Render, database TiDB Cloud Starter tương thích MySQL; có thể dùng khi tắt
VS Code và Backend local. Gói Render Free có thời gian chờ khi thức dậy sau lúc không sử dụng.
Tài khoản cloud có mật khẩu ngẫu nhiên riêng, lưu trong `Database/data/cloud-demo-accounts.json`
trên máy phát triển (bị loại khỏi Git); mật khẩu demo local bên dưới không áp dụng cho cloud.
APK thử nghiệm 1.0.8+9 trên LDPlayer dùng API online, có kiểm duyệt cộng đồng và tư vấn người thuê với Groq/Gemini. APK release chia sẻ ở `PhatHanh/Tro-Ha-Noi-1.0.8.apk`.
Credit Team Jutipier424 xuất hiện cuối web; trên app, xem nút thông tin ở góc màn hình đăng nhập hoặc mục Cá nhân.
Xem [hướng dẫn triển khai](docs/PHAT_HANH.md) để build lại APK và cấu hình thiết bị khác.

Ứng dụng Flutter tìm phòng trọ Hà Nội, có đăng ký/đăng nhập, ba vai trò và máy chủ dùng chung. Dữ liệu tài khoản, tin, yêu thích, lịch hẹn, đánh giá và báo cáo được lưu trong **MySQL** trên máy chủ; các điện thoại kết nối cùng API sẽ sử dụng cùng dữ liệu.

| Vai trò | Chức năng |
| --- | --- |
| Sinh viên / Người lao động | Tìm kiếm không dấu; lọc khu vực/giá/diện tích/tiện ích; sắp xếp; lưu phòng; gọi chủ trọ/mở bản đồ; đặt/hủy lịch xem; đánh giá 1–5 sao và sửa/xóa đánh giá của mình; báo cáo tin và xem kết quả |
| Chủ trọ | Đăng/sửa/xóa tin của mình; cập nhật còn phòng; xem trạng thái duyệt và lý do; xác nhận/từ chối/hoàn thành lịch hẹn; trả lời đánh giá |
| Quản trị viên | Thống kê; duyệt/từ chối/ẩn tin; khóa/mở tài khoản thường; ẩn/hiện đánh giá; xử lý báo cáo |

Tất cả tài khoản có hồ sơ và đổi mật khẩu. Vai trò được kiểm tra phía máy chủ; không chỉ ẩn nút trên ứng dụng. Đăng ký công khai chỉ có người tìm trọ và chủ trọ. Tài khoản admin được tạo riêng bằng lệnh tại máy chủ.

## Cộng đồng và tư vấn người thuê

Quản trị viên có hàng đợi gắn cờ, bằng chứng, xác nhận/bác bỏ, ngưỡng hạn chế đăng và xử lý giải trình. Người dùng nhận thông báo riêng; người thuê có nút Tư vấn trọ. Hỗ trợ Groq và Gemini bằng khóa chỉ lưu ở máy chủ; dùng dữ liệu/FAQ và quy tắc khi chưa bật AI hoặc nhà cung cấp lỗi. Giao diện hiển thị đúng nhà cung cấp và cần sự đồng ý tương ứng của người thuê. Xem [cách dùng, ngưỡng xử lý và bật AI](docs/CONG_DONG_VA_TU_VAN.md).

## Chạy ngay trên máy đang phát triển

Đứng tại `C:\Users\ADMIN\DACN`. Flutter đã được cài ở `.tools\flutter`; backend Python và thư viện đã được cài ở `Backend\.venv`.

**Terminal 1 — chạy MySQL và máy chủ API:**

```bat
scripts\start-local.cmd
```

Giữ terminal máy chủ mở. Database `tro_hanoi` đã có dữ liệu cũ và demo. Đăng nhập thử bằng `admin@demo.trohanoi.test`, `chutro1@demo.trohanoi.test` hoặc `sinhvien@demo.trohanoi.test`, mật khẩu demo chung `DemoTro@2026!`. Muốn tạo admin riêng, chạy `Backend\.venv\Scripts\python Backend\app.py create-admin`.

**Terminal 2 — chạy app trên máy ảo Android:**

```bat
cd Frontend
flutter pub get
flutter run
```

Nếu lệnh Flutter chưa được nhận trong CMD cũ:

```bat
set "PATH=C:\Users\ADMIN\DACN\.tools\flutter\bin;%PATH%"
```

Sau khi thay đổi native dependencies, dừng phiên chạy cũ bằng `q` và chạy lại hoàn toàn, không chỉ hot reload.

API mặc định trên Android Emulator là `http://10.0.2.2:8000`. Màn hình đăng nhập có **Cấu hình kết nối** để đổi máy chủ.

**Thử quy trình:** chủ trọ đăng phòng → admin duyệt tin → người tìm trọ tìm phòng, đặt lịch và đánh giá. Đã có 12 phòng, 5 tài khoản demo, 8 đánh giá, 4 lịch hẹn và 2 báo cáo để thử các vai trò. Dữ liệu cũ trên máy chủ SQLite đã được chuyển sang MySQL và có bản sao lưu; tài khoản cũ vẫn dùng mật khẩu cũ.

## Nhiều điện thoại và iPhone

Chạy API bằng `Backend\.venv\Scripts\python Backend\app.py serve --host 0.0.0.0`, kết nối điện thoại cùng Wi-Fi, đặt URL API là địa chỉ IPv4 của máy tính, ví dụ `http://192.168.1.20:8000`. Xem [hướng dẫn máy chủ](Backend/README.md) về firewall, iOS và HTTPS.

Build iOS cần macOS, Xcode và signing team của bạn; Windows không build IPA. iOS Simulator có thể dùng API trên cùng Mac qua `http://127.0.0.1:8000`. Khi phát hành dùng API HTTPS; native secure storage đã được cấu hình Keychain cho iOS.

## Kiểm tra và build

```bat
Backend\.venv\Scripts\python -m unittest discover -s Backend -p test_*.py -v
cd Frontend
flutter analyze
flutter test
flutter build apk --debug
```

APK: `Frontend/build/app/outputs/flutter-apk/app-debug.apk`.

Kiểm thử máy chủ bao gồm phân quyền/chủ sở hữu, duyệt lại tin, yêu thích riêng, đánh giá duy nhất và kiểm duyệt, lịch hẹn, báo cáo, khóa tài khoản, thu hồi phiên, mật khẩu băm, dữ liệu sau khởi động lại và xóa dữ liệu liên quan. Flutter có kiểm thử tìm kiếm, bộ lọc, đăng nhập/đăng xuất, lưu phiên, màn hình ba vai trò và yêu thích qua API giả lập.

## Cài trên máy khác

Yêu cầu Flutter stable tương thích dependencies (đã kiểm tra với 3.47.8), Python 3.11+, MySQL 8.0.16+ (đã kiểm tra 8.4.13), Android Studio/SDK cho Android; Xcode trên Mac cho iOS. Cấu hình MySQL qua `Backend/.env` theo [hướng dẫn database](Backend/README.md).

```bat
python -m venv Backend\.venv
Backend\.venv\Scripts\python -m pip install -r Backend\requirements.txt
cd Frontend
flutter pub get
```

`scripts/bootstrap.ps1` tự nhận Flutter trong `.tools`, sinh nền tảng còn thiếu và chạy kiểm tra Flutter. Không commit SDK `.tools`, môi trường `.venv` hoặc database `Database/data`.

## Cấu trúc

Đã có **web quản trị viên và quản lý trọ** trong `Frontend/Web/`, dùng chung Backend/MySQL với app.
Chạy `scripts\start-web.cmd`, mở `http://127.0.0.1:8000/web/`.
Phân quyền và hướng dẫn: [Frontend/Web/README.md](Frontend/Web/README.md).

```text
DACN/
├── Backend/       API Python, phân quyền, kiểm thử, cấu hình .env
├── Frontend/      Ứng dụng Flutter cho Android và iOS
├── Database/      Schema SQL, dữ liệu MySQL và bản sao lưu
├── scripts/       Lệnh khởi động và kiểm tra dùng chung
└── .tools/        SDK Flutter, MySQL và mã khung cũ (không nộp kèm mã nguồn)
```

Chạy các lệnh backend từ thư mục gốc `DACN`; chạy lệnh `flutter` trong `DACN/Frontend`.
Từ thư mục gốc cũng có thể dùng `scripts\start-local.cmd` để chạy backend và
`scripts\start-frontend.cmd` để chạy ứng dụng. Xem [Frontend](Frontend/README.md)
và [Database](Database/README.md) để biết đường dẫn mới.

- `Frontend/lib/api.dart`: HTTP API, phiên đăng nhập và lưu token bảo mật.
- `Frontend/lib/design.dart`: bộ màu, typography, thành phần chào đón và minh họa phòng vẽ trực tiếp bằng Flutter; giao diện không cần tải hình từ bên ngoài.
- `Frontend/lib/auth_screen.dart`: đăng ký/đăng nhập, cấu hình kết nối.
- `Frontend/lib/home_screen.dart`: điều hướng và chức năng theo vai trò.
- `Frontend/lib/room_detail.dart`: chi tiết, đánh giá, phản hồi, lịch hẹn và báo cáo.
- `Frontend/lib/profile_screen.dart`: hồ sơ, mật khẩu, đăng xuất và kết quả báo cáo.
- `Frontend/lib/room_widgets.dart`, `Frontend/lib/models.dart`: phòng, biểu mẫu, tìm kiếm và bộ lọc.
- `Backend/app.py`, `Database/schema.sql`: API và cơ sở dữ liệu.
- `Database/database.py`, `Backend/.env.example`: kết nối và cấu hình MySQL.
- `Backend/demo_data.py`: bộ dữ liệu demo, chạy lại không tạo trùng.
- `Backend/migrate_sqlite.py`: chuyển dữ liệu cũ sang MySQL, có backup và rollback.
- `Backend/test_api.py`, `Frontend/test/`: kiểm thử API và Flutter.

## Phạm vi hiện tại

Lộ trình đưa ứng dụng lên Google Play và App Store: [docs/PHAT_HANH.md](docs/PHAT_HANH.md).
Lệnh chuẩn bị AAB: `scripts/build-release.ps1`; cần API HTTPS và upload key riêng.

Đã có backend dùng chung có thể chạy tại máy tính hoặc triển khai lên máy chủ; **chưa triển khai hosting công khai**. Đồng bộ bằng tải lại/kéo xuống, chưa realtime. Hình phòng đang là minh họa. Đánh giá chưa xác minh đã thuê; giao diện nêu rõ. Chưa có upload ảnh, xác minh email/OTP, khôi phục mật khẩu qua email, chat, hợp đồng ký điện tử, cổng thanh toán trực tuyến hay push notification. Phát hành cửa hàng cần signing riêng và API HTTPS. Chi tiết vận hành, phân quyền và các endpoint nằm trong [Backend/README.md](Backend/README.md).
