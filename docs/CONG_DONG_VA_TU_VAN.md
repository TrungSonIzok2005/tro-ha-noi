# Kiểm duyệt cộng đồng và tư vấn cho người thuê — 1.0.7+8

## Đang hoạt động khi chưa có khóa AI

- Backend xếp hàng nội dung công khai: tên/mô tả tin phòng, tên tòa nhà, đánh giá và phản hồi chủ trọ. Nội dung mới được xếp hàng ngay trong cùng giao dịch lưu; dữ liệu cũ được rà lại lúc khởi động và mỗi 10 phút. Luồng nền không chặn đăng tin hoặc tìm phòng để chờ nhà cung cấp AI.
- Khi chưa có khóa AI, bộ quy tắc nhận diện một số cụm đe dọa, xúc phạm, kỳ thị, gạ gẫm và yêu cầu OTP/mật khẩu. Đây **không phải mô hình học máy** và không phát hiện được mọi cách nói tránh. Trích dẫn hoặc phủ định có thể bị gắn cờ nhầm; quản trị viên phải đọc ngữ cảnh.
- Chatbot chỉ dành cho tài khoản người thuê, tìm phòng đã duyệt/còn trống theo dữ liệu thực, hướng dẫn lịch hẹn, hóa đơn, QR và kiểm tra trước khi đặt cọc. Hiện dùng tìm kiếm và câu trả lời có sẵn, **chưa phải chatbot LLM**. Không tự tạo phòng, xác nhận chuyển khoản hay truy cập hóa đơn riêng.

## Dùng trên web và app

Quản trị viên: web → **An toàn cộng đồng**, hoặc app → Cá nhân → **An toàn cộng đồng**. Bấm Quét dữ liệu hiện có, chờ luồng nền rồi làm mới; web tự cập nhật khi trang đang mở. Mở bằng chứng, đọc ngữ cảnh, chọn Xác nhận vi phạm hoặc Bác bỏ, nhập lý do. Gắn cờ chưa tính vi phạm. Có thể ẩn tin/đánh giá bằng các mục kiểm duyệt hiện có; xác nhận ở mục cộng đồng dùng để tính vi phạm tài khoản.

Người dùng xem **Thông báo & cộng đồng** ở biểu tượng chuông hoặc Cá nhân, đọc lý do/thời hạn và gửi một đề nghị xem lại cho từng trường hợp đã xác nhận. Quản trị viên lọc Đề nghị xem lại, giữ nguyên hoặc thu hồi xác nhận; có thể gỡ hạn chế riêng mà giữ lại lịch sử. Khóa thủ công của admin vẫn là cơ chế riêng.

Người thuê: nút **Tư vấn trọ** ở trang tìm tòa nhà hoặc mục Cá nhân → Tư vấn tìm trọ. Ví dụ “Tìm phòng Cầu Giấy dưới 3 triệu, từ 20m² có điều hòa”. Chạm phòng được gợi ý để lấy dữ liệu mới nhất và xem chi tiết. Chatbot không thực hiện thay đổi dữ liệu hoặc giao dịch. Nội dung trò chuyện chỉ giữ trong bộ nhớ màn hình, nút thùng rác xóa hội thoại; máy chủ chỉ lưu bộ đếm giới hạn sử dụng.

Thông báo là hộp thư trong web/app, không phải email hoặc thông báo đẩy khi app đã đóng. Chuông app làm mới mỗi 30 giây khi ứng dụng hoạt động; web mỗi 20 giây khi tab hiển thị. Hộp thư hiển thị 50 thông báo gần nhất; trang kiểm duyệt tối đa 300 trường hợp gần nhất.

## Ngưỡng xử lý

| Số nội dung gốc đã được admin xác nhận | Hình thức |
| --- | --- |
| 1 | Thông báo cảnh báo và lý do |
| 3 | Hạn chế đăng/sửa nội dung 24 giờ |
| 5 | Hạn chế 7 ngày |
| 7 | Hạn chế 30 ngày |
| 10, 13, 16… | Mỗi mốc tiếp theo áp dụng 30 ngày |

Đếm tích lũy theo tài khoản, không có thời gian tự xóa lịch sử. Một tin/đánh giá/phản hồi/tên tòa chỉ tính một lần dù sửa, quét lại hoặc đổi mô hình. Mỗi bản nội dung và cấu hình phân tích được lưu bằng dấu băm; bằng chứng giữ bản đã quét, che số điện thoại/email, không đổi theo lần sửa sau.

Chỉ khi vượt sang mốc mới mới áp dụng thời hạn mới, không gia hạn mỗi lần mở app/quét/xác nhận trùng. Hết thời hạn tự hết hạn chế. Gỡ hạn chế giữ nguyên mốc đã áp dụng để không phạt lại cùng mốc. Nếu thu hồi xác nhận khiến tài khoản giảm mốc, hạn chế tự động đang có được gỡ, admin có thể quản lý khóa thủ công riêng nếu cần.

Hạn chế áp dụng cho đăng/sửa tin, tên tòa, đánh giá và phản hồi. Vẫn đăng nhập, xem phòng, đặt lịch, xem hóa đơn/thanh toán và gửi giải trình. Không tự khóa vĩnh viễn. Không suy diễn vi phạm từ danh tính, giới tính, dân tộc hoặc đánh giá tiêu cực chính đáng.

## Bật mô hình AI thật sau này

Adapter hiện hỗ trợ Google Gemini. Không có khóa nên chưa kiểm chứng gọi mô hình thật; đã kiểm thử giao thức bằng phản hồi giả lập và đường dự phòng khi lỗi. Tạo khóa trong [Google AI Studio](https://aistudio.google.com/apikey), kiểm tra mô hình hiện còn khả dụng và hỗ trợ [structured output](https://ai.google.dev/gemini-api/docs/structured-output). Hạn mức và cách nhà cung cấp sử dụng dữ liệu phụ thuộc gói; xem [bảng giá và chính sách dữ liệu hiện tại](https://ai.google.dev/gemini-api/docs/pricing).

Chỉ đặt trong Backend/.env khi chạy local hoặc Render → service → Environment khi chạy online:

```dotenv
GEMINI_API_KEY=<khoa-cua-ban>
AI_MODEL=<ten-mo-hinh-dang-ho-tro-JSON>
AI_MODERATION_ENABLED=1
```

Không thêm dấu `< >`, không đưa khóa vào Git, APK hoặc web. Giữ AI_MODERATION_ENABLED=0 nếu chưa đồng ý gửi nội dung công khai của người dùng tới nhà cung cấp. Bật biến này có nghĩa chủ hệ thống cho phép phân tích nội dung công khai, cần thông báo điều này trong chính sách riêng tư trước khi dùng với người thật. Gemini vẫn chỉ gắn cờ, không xác nhận hay xử phạt.

Chatbot yêu cầu người thuê bật **Cho phép tư vấn bằng Gemini AI** trước khi gửi câu hỏi/lịch sử gần nhất và dữ liệu phòng công khai. Mặc định tắt; không gửi thông tin phiên, hồ sơ thuê hoặc hóa đơn riêng. Có che một số số điện thoại/email, nhưng không thể bảo đảm tự phát hiện mọi dữ liệu riêng tư người dùng nhập. Không nhập OTP, mật khẩu hoặc thông tin ngân hàng. Tối đa 6 tin lịch sử mỗi yêu cầu, 1.000 ký tự câu hỏi, 8 tin/phút và 60 tin/ngày/tài khoản.

Nhà cung cấp có thời hạn chờ 15 giây, giới hạn kích thước đáp án và kiểm tra JSON. Mã phòng gợi ý chỉ được lấy từ danh sách máy chủ đã lọc; khóa luôn chỉ ở máy chủ. Nếu hết hạn mức/lỗi/JSON không hợp lệ, dùng quy tắc hoặc hướng dẫn/dữ liệu dự phòng, hiển thị rõ chế độ. Kết quả dự phòng được lưu theo lần phân tích đó; sửa nội dung hoặc đổi cấu hình mô hình sẽ tạo lần phân tích mới, không tự nhân đôi số vi phạm.

## Vận hành và kiểm thử

Chạy Backend/app.py serve như cũ; lúc khởi động tự thêm 4 bảng `community_items`, `community_accounts`, `notifications`, `assistant_limits`, không xóa dữ liệu hiện có. Luồng nền được khởi động trong lệnh serve. Nếu tự nhúng create_app vào một WSGI runner khác, cần khởi động `app.extensions['community'].start()` một lần cho mỗi tiến trình. Việc nhận công việc có khóa giao dịch và mã nhận việc; công việc bị gián đoạn hơn 120 giây được nhận lại.

Kiểm thử trong database `tro_test_<ngẫu nhiên>` riêng: phân quyền, hộp thư riêng, chống trùng, giải trình, ngưỡng 24 giờ/7 ngày/30 ngày, xác nhận đồng thời, hết hạn/gỡ hạn chế, giữ truy cập hóa đơn, lọc phòng, đồng ý gửi AI, lỗi nhà cung cấp và chống chèn HTML. Không tạo vi phạm hoặc xử phạt tài khoản thật để thử trên database online.
