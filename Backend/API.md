## API chính

Trừ `/health`, `/auth/login`, `/auth/web-login`, `/auth/register`, các endpoint API yêu cầu header `Authorization: Bearer <token>`.
Các trang và tài nguyên tĩnh `/web/` được phục vụ công khai; dữ liệu quản lý chỉ được trả qua API sau khi xác thực và kiểm tra quyền.

| Phương thức / đường dẫn | Ý nghĩa |
| --- | --- |
| POST `/auth/register`, `/auth/login` | Trả `token` và `user` |
| POST `/auth/web-login` | Đăng nhập web, chỉ cho `admin` và `landlord`; payload email/password |
| POST `/auth/logout`, `/auth/password` | Thu hồi phiên / đổi mật khẩu |
| GET, PUT `/me` | Đọc/sửa hồ sơ, không đổi quyền |
| GET, POST `/rooms` | Danh sách / đăng tin; scope `mine` cho chủ, `all` cho admin |
| GET, PUT, DELETE `/rooms/:id` | Chi tiết / sửa / xóa |
| PUT `/rooms/:id/availability` | Chủ trọ cập nhật phòng của mình; body `available`: boolean, giữ trạng thái duyệt |
| GET `/favorites`; PUT `/favorites/:roomId` | Yêu thích riêng; body `{ "saved": true }` |
| GET `/reviews?room=:id`; PUT `/rooms/:id/review` | Đọc / viết đánh giá; body `stars`, `comment` |
| GET `/reviews?scope=mine` | Chủ trọ xem đánh giá công khai của tất cả phòng mình sở hữu |
| DELETE `/reviews/:id`; PUT `/reviews/:id/reply` | Xóa của mình / chủ trả lời |
| GET, POST `/bookings`; PUT `/bookings/:id` | Lịch hẹn, body cập nhật `status` |
| GET, POST `/reports` | Báo cáo của mình hoặc toàn bộ cho admin |
| GET `/admin/users`, `/admin/stats` | Quản trị tài khoản, thống kê |
| PUT `/admin/users/:id` | Body `blocked`: boolean |
| PUT `/admin/rooms/:id` | Body `status`, `reason` |
| PUT `/admin/reviews/:id` | Body `hidden`: boolean |
| PUT `/admin/reports/:id` | Body `resolution`, đóng báo cáo |

## Tòa nhà và vị trí phòng — chỉ chủ trọ sở hữu

| Phương thức / đường dẫn | Nội dung |
| --- | --- |
| GET `/landlord/buildings` | Các tòa của chủ trọ, kèm `total_rooms`, `vacant_rooms`, `occupied_rooms`, `unavailable_rooms` |
| POST `/landlord/buildings` | Tạo tòa: `name`, `district`, `address`, `floors` (1–99), `notes` tùy chọn |
| PUT `/landlord/buildings/:id` | Sửa tòa; không giảm số tầng xuống dưới tầng đang có phòng |
| DELETE `/landlord/buildings/:id` | Chỉ xóa tòa không còn phòng; không xóa dây chuyền phòng/hóa đơn |
| PUT `/landlord/rooms/:id/location` | Gắn/chuyển phòng: `buildingId`, `roomNumber` (1–20 ký tự), `floor`; `buildingId: ""` để gỡ khỏi tòa |

`POST /rooms` và `PUT /rooms/:id` nhận thêm các trường vị trí trên trong cùng giao dịch.
Nếu không gửi `buildingId`, vị trí hiện tại được giữ để tương thích APK cũ.
Danh sách/chi tiết phòng trả thêm `buildingId`, `buildingName`, `buildingAddress`, `buildingDistrict`, `roomNumber`, `floor`.
Địa chỉ/khu vực tòa dùng cho tìm kiếm tòa trên app; không trả ghi chú hoặc hồ sơ quản lý riêng của chủ trọ.
Số phòng không trùng trong cùng một tòa (không phân biệt hoa thường); có thể trùng ở hai tòa khác nhau.
Phòng trống = `available=true` và không có lượt thuê `active`. Lượt thuê còn mở, kể cả quá hạn/chưa đến ngày vào,
vẫn giữ phòng. Phòng tạm ngừng = `available=false` và không có lượt thuê mở. Trạng thái duyệt tin độc lập với việc trống phòng.
Gắn/chuyển phòng không sửa địa chỉ tin đăng, kết quả duyệt, hợp đồng, người ở, hóa đơn hoặc thanh toán.
Quản trị viên và người thuê không truy cập API quản lý tòa nhà.

## Quản lý thuê và thu tiền — chỉ `landlord`, chỉ dữ liệu phòng mình sở hữu

| Phương thức / đường dẫn | Nội dung |
| --- | --- |
| GET, POST `/landlord/leases` | Danh sách / tạo lượt thuê và người đại diện; POST: `room_id`, `tenant_name`, `tenant_phone`, `start_date`, `end_date`, `monthly_rent`, `deposit`, `max_occupants`, `notes` |
| PUT `/landlord/leases/:id` | Gia hạn/cập nhật: `end_date`, `monthly_rent`, `max_occupants`, `notes` |
| PUT `/landlord/leases/:id/tenant-account` | Liên kết tài khoản xem hóa đơn; body `tenant_email`, để rỗng để gỡ. Chỉ chủ sở hữu, chỉ tài khoản `tenant` đang hoạt động |
| POST `/landlord/leases/:id/end` | Trả phòng, body `actual_end_date`; giữ hồ sơ và công nợ |
| POST `/landlord/leases/:id/residents` | Thêm người: `name`, `phone` (có thể rỗng), `move_in`, `notes` |
| POST `/landlord/residents/:id/leave` | Ghi nhận rời phòng, body `move_out` |
| GET, POST `/landlord/invoices` | Danh sách / lập hóa đơn; POST: `lease_id`, `period` (YYYY-MM), `due_date`, `rent`, `electricity_units`, `electricity_rate`, `water_units`, `water_rate`, `service_fee`, `discount`, `notes` |
| PUT `/landlord/invoices/:id` | Sửa chi tiết hóa đơn chưa thu tiền, không thay kỳ thu |
| POST `/landlord/invoices/:id/payments` | Ghi nhận đã nhận tiền: `amount`, `paid_on`, `method` (`cash`/`transfer`), `reference`, `request_key` |

Ngày theo ISO `YYYY-MM-DD`, tiền và số lượng là số nguyên, đơn vị tiền VNĐ. Tiền phòng tháng lẻ
do chủ trọ nhập, không tự chia theo ngày. Tiền cọc không tự trừ vào hóa đơn. Đây là sổ thu tiền thủ công.
Mã `request_key` (16–80 ký tự chữ/số/gạch) phải được giữ nguyên khi thử lại cùng phiếu thu sau lỗi mạng;
cùng mã/cùng nội dung trả lại kết quả cũ, cùng mã/khác nội dung trả 409. Tổng thu không vượt tổng hóa đơn.
Thời hạn/số người/công nợ do Backend tính; các giá trị client gửi như `paid`, `remaining`, `occupant_count`
không được dùng làm nguồn dữ liệu.

POST `/landlord/leases` có thể nhận thêm `tenant_email` để liên kết ngay khi tạo.
Mối liên kết lưu bằng ID tài khoản trong `rental_tenant_links`; không suy đoán quyền từ tên hay số điện thoại.

## Hóa đơn người thuê — chỉ `tenant`

| Phương thức / đường dẫn | Nội dung |
| --- | --- |
| GET `/tenant/invoices` | Chỉ hóa đơn của các lượt thuê liên kết với tài khoản hiện tại. Có tổng/đã thu/còn nợ/trạng thái/số phiếu thu; không kèm toàn bộ lịch sử |
| GET `/tenant/invoices/:id` | Chi tiết và lịch sử số tiền/ngày/hình thức thu của hóa đơn được phép đọc; mã yêu cầu chống trùng và ghi chú thu nội bộ không được trả về |

Không có API người thuê sửa hóa đơn hoặc tự đánh dấu đã thanh toán. Hóa đơn tài khoản khác trả 404.
Các truy vấn danh sách phòng tính điểm đánh giá theo nhóm; danh sách thuê/hóa đơn lấy các bản ghi con theo lô.

## Thanh toán QR theo hóa đơn

| Phương thức / đường dẫn | Nội dung |
| --- | --- |
| GET, PUT `/landlord/payment-profile` | Chủ trọ xem/lưu ngân hàng nhận tiền. PUT: `bank_name`, `account_number` (6–40 chữ/số), `account_name`, `instructions`, `enabled` (boolean), `qr_image` (data URI PNG/JPG/JPEG/WebP). Lần đầu hoặc khi đổi tài khoản phải gửi ảnh; bỏ ảnh để giữ QR hiện tại |
| GET `/tenant/invoices/:id/transfer` | Chỉ người thuê được liên kết: số tiền còn nợ, `memo`, QR chủ trọ đang bật, `has_pending` và thông báo của chính người gửi |
| POST `/tenant/invoices/:id/transfer-requests` | Báo đã chuyển: `amount`, `paid_on`, `reference`, `request_key` (16–80 chữ/số/gạch), `profile_revision` lấy từ QR vừa xem. Không tạo phiếu thu hoặc tự giảm nợ |
| POST `/tenant/transfer-requests/:id/cancel` | Người gửi hủy thông báo còn chờ; không hủy/hoàn giao dịch ngân hàng |
| GET `/landlord/transfer-requests` | Chủ trọ xem yêu cầu thuộc phòng của mình, kèm tài khoản nhận tiền tại thời điểm gửi |
| POST `/landlord/transfer-requests/:id/review` | Chủ trọ đối chiếu: `decision` = `approved` / `rejected`, `review_note` tối đa 500 ký tự (bắt buộc ít nhất 2 khi từ chối) |

Ảnh riêng tư lưu trong MySQL, không cung cấp URL công khai. Nhận ảnh tĩnh PNG/JPG/JPEG/WebP tối đa
10 MB, tối đa 16 triệu điểm ảnh, cạnh 100–10000 px. Backend tự thu nhỏ cạnh dài về tối đa 2048 px,
xoay đúng EXIF, ghép nền trắng cho ảnh trong suốt, loại metadata và chuẩn hóa PNG tối đa 2 MB.
Ảnh nhiều chi tiết có thể được thu nhỏ thêm, đến cạnh dài 768 px; ảnh quá dài/hẹp cần cắt vùng QR.
Giới hạn request chỉ riêng endpoint PUT cấu hình QR là 15 MB để chứa base64; các endpoint khác giữ 64 KB.
File không giải mã được, quá lớn hoặc quá nhỏ có thông báo riêng. Upload lỗi không thay QR đang lưu.

Một hóa đơn chỉ có một thông báo đang chờ. Giữ nguyên request key và nội dung khi thử lại sau lỗi mạng.
Backend khóa hóa đơn khi tạo, hủy, xác nhận hoặc ghi phiếu thu; xác nhận lại không tạo phiếu thu thứ hai.
Không sửa hóa đơn/thu thủ công khi còn thông báo chờ. Đổi QR tạo revision mới; yêu cầu từ màn hình cũ
bị từ chối 409 để tải lại. QR bị tắt hoặc chủ trọ bị khóa không nhận yêu cầu mới.

Đây là chuyển khoản qua ứng dụng ngân hàng bằng QR có sẵn và đối chiếu thủ công. Chưa tích hợp webhook
ngân hàng/cổng thanh toán, nên không suy ra đã nhận tiền từ thao tác bấm nút của người thuê.

