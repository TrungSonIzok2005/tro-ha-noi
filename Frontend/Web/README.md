# Web quản lý Trọ Hà Nội

Web dùng chung API Python và MySQL với ứng dụng Flutter. Không cần Node.js, npm
hoặc máy chủ frontend riêng. Backend phục vụ các file HTML/CSS/JavaScript trong thư mục này.

## Chạy

Từ thư mục gốc `C:\Users\ADMIN\DACN`:

```bat
scripts\start-web.cmd
```

Mở `http://127.0.0.1:8000/web/` trong Chrome hoặc Edge. Nếu Backend đã chạy từ trước
khi thêm code web, dừng terminal Backend cũ bằng Ctrl+C rồi chạy lại.
Lệnh `scripts\start-local.cmd` cũng phục vụ web tại cùng địa chỉ.

- Khu vực admin: `http://127.0.0.1:8000/web/admin/`
- Khu vực quản lý trọ: `http://127.0.0.1:8000/web/landlord/`

## Phân vùng chức năng

| Chức năng | Quản trị viên (`admin`) | Quản lý trọ (`landlord`) |
| --- | --- | --- |
| Tổng quan | Thống kê toàn hệ thống | Thống kê phòng và lịch của mình |
| Xem phòng | Toàn bộ tin đăng | Chỉ phòng mình sở hữu |
| Thêm/sửa nội dung phòng | Không | Có; nội dung mới/sửa chờ duyệt |
| Còn phòng/đã cho thuê | Không | Chỉ phòng mình, giữ kết quả duyệt |
| Xóa tin | Có, có xác nhận | Chỉ tin của mình, có xác nhận |
| Duyệt/từ chối/ẩn tin | Có | Không |
| Tài khoản người dùng | Xem, khóa/mở khóa tài khoản thường | Không |
| Lịch hẹn | Theo dõi toàn hệ thống | Xác nhận/từ chối/hoàn thành/hủy lịch phòng của mình |
| Người ở / thời hạn thuê | Không truy cập hồ sơ thuê riêng | Tạo lượt thuê, thêm/rời người ở, số người, gia hạn và trả phòng |
| Hóa đơn / thu tiền | Không truy cập sổ thu riêng | Lập hóa đơn, điện nước/phí, thu nhiều đợt và theo dõi nợ |
| Đánh giá | Xem, ẩn/hiện | Xem và phản hồi đánh giá công khai phòng của mình |
| Báo cáo | Xem và ghi kết quả xử lý | Xem báo cáo do chính mình gửi từ app |
| Hồ sơ/đổi mật khẩu | Tài khoản của mình | Tài khoản của mình |
| Tìm kiếm/lọc/phân trang/CSV | Trong phạm vi dữ liệu được phép | Trong phạm vi dữ liệu được phép |

“Quản lý trọ” sử dụng tài khoản chủ trọ hiện có, chưa có vai trò nhân viên được ủy quyền
quản lý tài sản của người khác. Hồ sơ thuê và sổ thu chỉ thuộc chủ trọ sở hữu phòng.

## Tòa nhà & phòng

Chủ trọ vào **Tòa nhà & phòng → Thêm tòa nhà**, nhập tên, khu vực, địa chỉ và số tầng.
Chọn **Xem phòng** để mở sơ đồ theo tầng hoặc **Xem phòng trống** để chỉ hiện phòng có thể nhận khách.
Trong tòa, chọn **Thêm phòng trong tòa** để tạo tin mới (vẫn chờ quản trị duyệt), hoặc **Gắn phòng đã có**.
Mỗi phòng có số phòng riêng và tầng; không trùng số phòng trong một tòa. Nút **Vị trí** cho phép chuyển/gỡ phòng.
Phòng cũ chưa gắn tòa vẫn dùng bình thường. Tòa còn phòng không thể bị xóa.

Màu xanh lá: phòng trống; xanh dương: có lượt thuê đang mở/giữ chỗ; xám: tạm ngừng nhận khách.
Số liệu được cập nhật khi tạo/kết thúc lượt thuê hoặc đổi tình trạng phòng. Tin chưa duyệt có thể trống
nhưng chưa hiển thị cho người tìm trọ. Tính năng tòa nhà chỉ dành cho chủ trọ, không xuất hiện ở khu vực admin.

Thêm dữ liệu giả lập (sau `demo_data.py`):

```powershell
Backend\.venv\Scripts\python.exe Backend\demo_buildings.py
```

Tạo thêm 6 tòa, 48 phòng (24 trống, 18 có lượt thuê, 6 tạm ngừng), 18 lượt thuê,
36 người ở, 36 hóa đơn, 18 phiếu thu, 12 đánh giá và 6 lịch hẹn. Chủ Minh có 4 tòa, chủ Lan có 2 tòa.
Tất cả gắn nhãn DEMO; chạy lại không nhân bản, không đổi mật khẩu và không ghi đè chỉnh sửa.
Các phòng/đánh giá/lịch hẹn/hóa đơn dùng chung API nên xuất hiện trên app sau khi làm mới.

## Người ở, thời gian thuê và thanh toán

1. Vào **Người ở & thời hạn thuê → Tạo lượt thuê**, chọn phòng, nhập người đại diện,
   ngày vào/kết thúc, tiền thuê, tiền cọc và sức chứa. Người đại diện tự được thêm vào danh sách.
2. Mở **Chi tiết** để thêm người ở cùng, ghi nhận người rời phòng, gia hạn hoặc trả phòng.
   Web hiển thị số ngày đã ở, số người hiện tại, còn bao nhiêu ngày và cảnh báo sắp hết hạn trong 30 ngày/quá hạn.
   Chọn **Liên kết tài khoản**, nhập email đăng nhập app của người thuê để cấp quyền xem hóa đơn.
   Cũng có thể nhập email này ngay lúc tạo lượt thuê. Tài khoản phải có vai trò người tìm trọ và đang hoạt động.
3. Vào **Hóa đơn & thu tiền → Lập hóa đơn**, chọn lượt thuê và kỳ tháng. Tổng tiền = tiền phòng
   + số điện × giá điện + số nước × giá nước + phí khác − giảm trừ. Kỳ thu phải thuộc thời gian thuê;
   mỗi lượt thuê chỉ có một hóa đơn cho mỗi tháng. Tiền phòng tháng lẻ cần nhập số tiền đã thỏa thuận, không tự chia ngày.
4. Chọn **Thu tiền**, nhập số tiền đã thực nhận và chọn tiền mặt/chuyển khoản. Có thể thu nhiều đợt;
   web hiển thị chưa thu, thu một phần, quá hạn hoặc đã thu đủ. Chi tiết lưu lịch sử từng phiếu thu, có in và xuất CSV.

Quy tắc:

- Ngày ở được tính theo giờ Việt Nam. Người rời phòng hôm nay không còn được tính vào số người hiện tại.
- Lượt thuê chưa kết thúc giữ phòng ở trạng thái đã thuê, kể cả khi quá hạn. Dùng **Trả phòng** để mở lại phòng.
- Thêm người không vượt sức chứa, ngày vào/rời phải hợp lệ; chỉ có một lượt thuê chưa kết thúc cho mỗi phòng.
- Gia hạn và đổi giá thuê không thay đổi số tiền của hóa đơn đã lập.
- Đổi tình trạng phòng thủ công hoặc sửa tin không thể mở phòng còn lượt thuê đang hoạt động.
- Phòng đã có lịch sử thuê không thể xóa, kể cả admin, để bảo toàn hồ sơ và thu tiền.
- Trả phòng vẫn giữ hóa đơn/công nợ; chủ trọ có thể tiếp tục thu nợ sau khi người thuê rời đi.
- Hóa đơn chỉ sửa được khi chưa có phiếu thu. Không xóa hoặc sửa phiếu thu đã xác nhận.
- Tiền đặt cọc theo dõi riêng, chưa có luồng tự quyết toán/hoàn cọc.
- Đây là **sổ thu thủ công sau khi nhận tiền**; chưa tích hợp ngân hàng, ví hoặc cổng thanh toán trực tuyến.
- Người thuê xem hóa đơn trên app ở tab **Hóa đơn**, chỉ đọc dữ liệu của lượt thuê đã liên kết với tài khoản mình.
  Không tự liên kết bằng tên/số điện thoại. Chủ trọ cần xác nhận đúng email; gỡ liên kết sẽ thu hồi quyền đọc qua API.
- Web chưa tạo văn bản hợp đồng pháp lý/PDF hoặc hóa đơn điện tử có giá trị thuế.

Backend tự tạo các bảng `rental_leases`, `rental_residents`, `rental_invoices`, `rental_payments`, `rental_tenant_links`
khi khởi động lại. Không cần xóa hoặc tạo lại database hiện có. Dữ liệu demo cũ chưa tự sinh hồ sơ thuê;
muốn thêm demo hóa đơn đã liên kết đúng tài khoản, chạy từ thư mục gốc:

```bat
Backend\.venv\Scripts\python Backend\demo_rentals.py
```

Lệnh thêm riêng 2 phòng demo, 2 lượt thuê, 3 người ở, 6 hóa đơn và 4 phiếu thu, không đặt lại mật khẩu
hay sửa hồ sơ cũ. Hai tài khoản `sinhvien@demo.trohanoi.test` và `nguoilaodong@demo.trohanoi.test`
mỗi tài khoản xem được 3 hóa đơn riêng (chưa thu, quá hạn/thu một phần, đã thu đủ).
Chạy lại không tạo trùng hoặc khôi phục các chỉnh sửa đã thực hiện trên bộ demo này.

## Tải dữ liệu và độ phản hồi

Web chỉ tải các nhóm dữ liệu cần cho mục đang mở; chuyển lại một mục trong 30 giây sẽ dùng dữ liệu vừa tải.
Sau thao tác ghi, các nhóm dữ liệu liên quan được đánh dấu cần làm mới. Nút **Làm mới** luôn yêu cầu
dữ liệu mới từ server, có thanh tiến trình mảnh và giữ bảng cũ khi chờ hoặc khi lỗi mạng.
Tìm kiếm được gộp sau 140 ms ngừng gõ. Các yêu cầu GET trùng đang chạy được dùng chung.
Danh sách thuê/hóa đơn lấy người ở và phiếu thu theo lô, không truy vấn thêm riêng từng dòng.

Tài khoản người tìm phòng (`tenant`) không đăng nhập web quản lý được. Sinh viên/người lao động
tiếp tục sử dụng app. Backend kiểm tra quyền và chủ sở hữu ở từng API; đổi URL hoặc sửa
giao diện trên trình duyệt không cấp thêm quyền.

## Demo cục bộ

- Admin: `admin@demo.trohanoi.test`
- Quản lý trọ thứ nhất: `chutro1@demo.trohanoi.test`
- Quản lý trọ thứ hai: `chutro2@demo.trohanoi.test`
- Mật khẩu demo chung: `DemoTro@2026!`

Chọn đúng tab vai trò khi đăng nhập. Hai chủ trọ có danh sách phòng riêng biệt.
Các tài khoản này chỉ phục vụ demo; không dùng mật khẩu demo công khai trên production.

## Cấu trúc

- `index.html`: trang gốc.
- `assets/app.js`: đăng nhập, định tuyến, gọi API, màn hình và biểu mẫu.
- `assets/core.mjs`: cấu hình quyền, lọc dữ liệu, định dạng và xuất CSV.
- `assets/rentals.mjs`, `assets/rentals.css`: quản lý thuê, người ở, hóa đơn và thu tiền.
- `assets/styles.css`: giao diện responsive, sidebar, bảng và hộp thoại.
- `assets/brand.svg`: biểu tượng dùng cùng thương hiệu với app.
- `../../Backend/web_portal.py`: các route phục vụ web và security headers.
- `../../Backend/rentals.py`: nghiệp vụ thuê và sổ thu, xác thực chủ sở hữu ở từng endpoint.

Token chỉ lưu trong sessionStorage của tab trình duyệt. Đăng xuất thu hồi token trên server.
Hết phiên hoặc bị khóa sẽ quay về đăng nhập. Đổi mật khẩu thu hồi các phiên web và app.
Web và API chạy cùng origin; không mở CORS. Nội dung người dùng được escape trước khi hiển thị.

## Kiểm thử

Từ thư mục gốc:

```bat
Backend\.venv\Scripts\python -m unittest discover -s Backend -p test_api.py -v
```

Kiểm thử trình duyệt dùng Chrome/Edge cài sẵn; tạo database MySQL `tro_test_*` riêng rồi xóa
sau khi kiểm thử, không sửa dữ liệu vận hành:

```bat
Backend\.venv\Scripts\python -m pip install -r Backend\requirements-dev.txt
Backend\.venv\Scripts\python -m unittest discover -s Backend -p test_web_ui.py -v
```

Có thể chỉ định đường dẫn trình duyệt bằng biến `TEST_BROWSER_EXECUTABLE`.
Ảnh kiểm tra giao diện được ghi vào `Frontend/build/web-qa/` (không đưa vào Git).
Hướng dẫn triển khai HTTPS xem `docs/PHAT_HANH.md`; web hiện được phục vụ từ máy phát triển.

## Nhận thanh toán QR

Đăng nhập tài khoản chủ trọ → **Thanh toán QR** → **Thêm QR nhận tiền**. Nhập đúng ngân hàng,
số tài khoản, tên chủ tài khoản và tải QR có sẵn từ ứng dụng ngân hàng (PNG/JPG/JPEG/WebP tối đa 10 MB,
16 triệu điểm ảnh, mỗi cạnh tối thiểu 100 px). Ảnh điện thoại lớn được tự thu nhỏ khi lưu;
Backend xoay đúng ảnh, bỏ metadata và giữ PNG riêng tư tối đa 2 MB. HEIC/HEIF cần xuất sang JPG/PNG,
không chỉ đổi tên đuôi file. Dùng QR nhận tiền không cố định số tiền/nội dung.
Tick **Cho phép người thuê thanh toán bằng QR** để bật; nếu bỏ tick, ảnh vẫn được lưu nhưng người thuê chưa thấy QR.

Người thuê mở hóa đơn trong app để xem QR và gửi thông báo đã chuyển khoản. Trên web, bấm
**Làm mới** → **Đối chiếu**, kiểm tra tiền thực vào ngân hàng rồi chọn **Đã nhận tiền** hoặc
**Từ chối yêu cầu** kèm lý do. Xác nhận tạo phiếu thu và giảm công nợ đúng một lần. Khi còn
yêu cầu chờ, cần xử lý trước khi sửa hóa đơn hoặc thu thủ công để tránh ghi trùng.
