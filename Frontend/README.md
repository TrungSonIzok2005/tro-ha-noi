# Frontend — ứng dụng Trọ Hà Nội

Mã Flutter dùng chung cho Android và iOS.

Web quản lý nằm tại [Web/](Web/README.md), phục vụ bởi Backend ở `/web/`.
Web hoạt động độc lập với lệnh `flutter run` và dùng chung dữ liệu với app.

## Tìm tòa nhà trước, chọn phòng sau (1.0.6)

Tài khoản sinh viên/người lao động mở tab **Tìm tòa nhà**, tìm theo tên tòa, địa chỉ hoặc khu vực,
sau đó chọn **Xem phòng trong tòa**. Danh sách đầu tiên hiển thị số phòng trống, giá từ và địa chỉ;
bước tiếp theo chỉ hiển thị các phòng trống của tòa đã chọn, có tìm số phòng/tầng, lưu yêu thích,
xem chi tiết, đánh giá và đặt lịch như trước. Nút quay lại giữ tìm kiếm và bộ lọc ban đầu.

Bộ lọc giá/diện tích/tiện ích phải cùng khớp một phòng còn trống; tòa không có phòng phù hợp không xuất hiện.
Chỉ các tin đã duyệt và còn phòng từ API công khai được dùng để dựng danh sách.
Phòng chưa được chủ trọ gắn tòa vẫn được gom theo chủ trọ, địa chỉ và khu vực thành nhóm nhà trọ;
đây chỉ là cách hiển thị, không tạo/sửa tòa hoặc chuyển phòng trong database.
Mã gom nhóm và thẻ hiển thị ở `lib/tenant_building_discovery.dart`; không gọi API quản lý riêng của chủ trọ.

## Quản lý tòa nhà dành cho chủ trọ (1.0.5)

Tài khoản chủ trọ có tab **Tòa nhà**: tạo/sửa/xóa tòa trống, xem sơ đồ theo tầng,
lọc phòng trống/đang thuê/tạm ngừng, thêm phòng mới hoặc gắn phòng đã có.
Nút **Vị trí** trên phòng cho phép chuyển tòa/tầng/số phòng hoặc gỡ khỏi tòa.
Màn hình đăng/sửa tin cũng cho chọn tòa và vị trí; chi tiết phòng hiển thị tên tòa, số phòng và tầng.
Sửa vị trí giữ lịch sử thuê và hóa đơn. Nội dung tin mới/sửa vẫn chờ quản trị duyệt.
Tab chỉ dành cho chủ trọ, không xuất hiện với người thuê hoặc admin.

Mã ở `lib/landlord_buildings.dart`. Chỉ tải dữ liệu khi mở tab; giữ dữ liệu trong phiên,
có kéo xuống hoặc nút tải lại và làm mới khi quay lại sau 30 giây. Thay đổi dùng chung API với web.
Các tài khoản demo chủ Minh/chủ Lan có sẵn tòa nhà và phòng; mật khẩu cloud được lưu riêng trên máy.

Người thuê có tab **Hóa đơn**: xem tổng, chi tiết điện nước/phí, đã thu/còn nợ và lịch sử thu tiền.
Chủ trọ liên kết email tài khoản trong chi tiết lượt thuê trên web; người thuê không tự xác nhận đã thanh toán.
Mã giao diện nằm ở `lib/tenant_invoices.dart`, API chỉ đọc tại `/tenant/invoices`.

Danh sách phòng sử dụng `SliverList.builder` để dựng khi cuộn, giữ vị trí theo tab và chỉ tải lại sau
khi chi tiết phòng thực sự thay đổi. Lưu yêu thích cập nhật tại chỗ, không tải lại toàn bộ dữ liệu.
Hóa đơn tải khi mở tab, giữ dữ liệu trong bộ nhớ phiên và có thể kéo xuống/nút tải lại để cập nhật ngay.

- `lib/`: giao diện, kết nối API và các chức năng theo vai trò.
- `test/`: kiểm thử Flutter.
- `android/`, `ios/`: cấu hình nền tảng.
- `pubspec.yaml`: cấu hình và thư viện.

Từ thư mục gốc `DACN`, chạy `scripts\start-frontend.cmd`.
Hoặc mở terminal tại `DACN/Frontend`:

```bat
flutter pub get
flutter run
```

Khởi động backend bằng `scripts\start-local.cmd` từ thư mục gốc trước khi đăng nhập.
Android Emulator dùng API `http://10.0.2.2:8000`.

Kiểm tra và build trong thư mục này:

```bat
flutter analyze
flutter test
flutter build apk --debug
```

APK nằm tại `Frontend/build/app/outputs/flutter-apk/app-debug.apk`, tính từ thư mục gốc.
Build iOS cần macOS và Xcode; chưa được kiểm chứng trên máy hiện tại.

## Thanh toán QR trên app

Người thuê → **Hóa đơn** → mở hóa đơn → **Thanh toán bằng QR**. Màn hình hiển thị QR chủ trọ,
số tiền, tài khoản và nội dung chuyển khoản để sao chép. Chụp màn hình hoặc chia sẻ ảnh QR,
mở ứng dụng ngân hàng và chọn quét từ ảnh; kiểm tra người nhận, nhập số tiền/nội dung rồi chuyển.
Sau khi ngân hàng báo thành công, quay lại app bấm **Tôi đã chuyển khoản** và gửi chủ trọ xác nhận.

Thông báo chờ không làm giảm công nợ. Chủ trọ đối chiếu trên web rồi xác nhận; app tự làm mới
15 giây khi đang mở màn hình có yêu cầu chờ, hoặc người thuê có thể kéo để tải lại. Người gửi có
thể hủy thông báo còn chờ; đây không phải thao tác hoàn tiền ngân hàng. QR phải được chủ trọ tải
lên web trước; tài khoản demo chưa gán QR nhận tiền.

## Biểu tượng ứng dụng

Icon dùng ngôi nhà trắng, cửa sổ vàng trên nền xanh của Trọ Hà Nội.
Nguồn chỉnh sửa: `assets/branding/app-icon.svg`; ảnh gốc: `assets/branding/app-icon.png`.
Android có icon thường, adaptive và monochrome; icon iPhone/iPad đã xuất đủ kích thước.

Sau khi chỉnh SVG, chạy từ thư mục gốc (cần `Backend/requirements-dev.txt` và Chrome/Edge):

```bat
Backend\.venv\Scripts\python scripts\generate-app-icons.py
```

Script xuất lại PNG Android/iOS. Khi đổi hình dáng logo, cập nhật hai vector Android
`ic_launcher_foreground.xml` và `ic_launcher_monochrome.xml` tương ứng trước khi build.
