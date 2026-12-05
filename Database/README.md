# Database — MySQL

Tòa nhà được lưu trong `buildings`, vị trí phòng trong `building_rooms` (mỗi phòng thuộc tối đa một tòa).
Hai bảng mới được tạo tự động lúc Backend khởi động; không cần xóa/import lại dữ liệu cũ.
`building_rooms` có khóa ngoại tới phòng và tòa, số phòng duy nhất trong mỗi tòa.
Chỉ quan hệ vị trí được xóa cùng phòng; xóa tòa còn phòng bị từ chối để bảo toàn lịch sử thuê/thu tiền.
Chạy `Backend\.venv\Scripts\python.exe Backend\demo_buildings.py` để bổ sung bộ demo tòa nhà sau bộ demo tài khoản.

- `schema.sql`: cấu trúc bảng MySQL; backend tự tạo các bảng còn thiếu khi khởi động.
- `legacy_sqlite_schema.sql`: cấu trúc SQLite cũ, chỉ phục vụ kiểm thử chuyển dữ liệu.
- `data/mysql/`: dữ liệu MySQL cục bộ đang sử dụng.
- `data/mysql.ini`: cấu hình đường dẫn và cổng MySQL cục bộ.
- `data/backups/`: bản sao lưu dữ liệu cũ.
- `data/tro.sqlite3`: bản dữ liệu SQLite cũ để đối chiếu; API không sử dụng.

Không sửa hoặc di chuyển `data/mysql/` khi MySQL đang chạy. Thư mục `data/` được
loại khỏi Git; chứa dữ liệu và thông tin quản trị riêng của máy.
Cấu hình kết nối của API nằm ở `Backend/.env`, mẫu tại `Backend/.env.example`.

Từ thư mục gốc `DACN`:

```bat
scripts\start-local.cmd
```

Các công cụ Python thao tác database được giữ trong Backend để dùng chung kết nối,
hàm băm mật khẩu và môi trường Python. Tạo thêm dữ liệu demo (chạy lại không tạo trùng):

```bat
Backend\.venv\Scripts\python Backend\demo_data.py
```

Tài khoản demo và hướng dẫn MySQL Workbench nằm trong [Backend/README.md](../Backend/README.md).
Việc sắp xếp thư mục giữ nguyên database `tro_hanoi`, tài khoản và dữ liệu hiện có.

## Quản lý thuê và sổ thu trên web

Backend tự tạo thêm các bảng khi chạy phiên bản mới:

- `rental_leases`: phòng, người đại diện, ngày vào/kết thúc/trả thực tế, giá thuê, cọc, sức chứa.
- `rental_residents`: danh sách người ở với ngày vào/rời; số người hiện tại được tính từ dữ liệu này.
- `rental_invoices`: một hóa đơn cho mỗi lượt thuê/tháng, chi tiết điện nước/phí và tổng tiền.
- `rental_payments`: các đợt thu tiền, ngày nhận, hình thức và mã chống ghi trùng.
- `rental_tenant_links`: liên kết lượt thuê với ID tài khoản người thuê để đọc hóa đơn trên app.

Các bảng liên kết đến phòng qua lượt thuê; chỉ chủ sở hữu phòng được truy cập API quản lý thuê.
Không xóa phòng đã có lịch sử thuê để bảo toàn hóa đơn và phiếu thu. Dữ liệu cũ không bị thay thế.
Người thuê chỉ đọc hóa đơn qua liên kết tài khoản được chủ trọ xác nhận, không qua tên/số điện thoại.

## Thanh toán bằng QR của chủ trọ

- `rental_payment_profiles`: mỗi chủ trọ có ngân hàng, số/tên tài khoản, ảnh QR PNG riêng tư, trạng thái bật/tắt và revision cấu hình.
- `rental_transfer_requests`: thông báo chuyển khoản của người thuê, thông tin người nhận tại thời điểm gửi, mã chống trùng và kết quả đối chiếu.

Backend tự tạo hai bảng mới khi khởi động; giữ nguyên các bảng và dữ liệu cũ. Trạng thái thông báo là
`pending`, `approved`, `rejected` hoặc `cancelled`. Chỉ khi chủ trọ xác nhận `approved`, Backend mới
tạo một bản ghi `rental_payments`. Không thêm tài khoản ngân hàng/QR giả vào dữ liệu demo vận hành;
chủ trọ cần tải lên QR thật của mình. Ảnh thử và giao dịch giả chỉ dùng trong database kiểm thử riêng.
