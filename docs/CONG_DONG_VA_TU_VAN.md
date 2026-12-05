# Kiểm duyệt cộng đồng và tư vấn cho người thuê — 1.0.8+9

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

Adapter hỗ trợ Groq và Google Gemini. Lần thử Gemini từ Render đã gặp điều kiện khu vực/gói miễn phí (`region_unavailable`); có thể chọn Groq cho môi trường này. Chỉ chuyển sang mô hình thật khi đã đặt khóa máy chủ và kiểm tra câu trả lời có `ai_used=true`, `mode=groq` hoặc `mode=gemini`. Có cấu hình chưa đồng nghĩa gọi mô hình thành công.

Groq: tạo khóa tại [Groq Console](https://console.groq.com/keys), chọn mô hình hỗ trợ [Strict Structured Outputs](https://console.groq.com/docs/structured-outputs). Cấu hình đề xuất hiện tại là `openai/gpt-oss-20b`; kiểm tra [hạn mức tài khoản](https://console.groq.com/docs/rate-limits) vì gói Free có giới hạn yêu cầu và token. Groq là nhà cung cấp API của mô hình này; không cần khóa OpenAI.

Chỉ đặt trong Backend/.env khi chạy local hoặc Render → service → Environment khi chạy online:

```dotenv
AI_PROVIDER=groq
GROQ_API_KEY=<khoa-Groq-cua-ban>
AI_MODEL=openai/gpt-oss-20b
AI_MODERATION_ENABLED=1
```

Không thêm dấu `< >` hoặc ngoặc kép trong giá trị Environment trên Render. Giữ nguyên các biến MySQL. Có thể giữ khóa Gemini cũ: `AI_PROVIDER=groq` chỉ dùng `GROQ_API_KEY`, không tự chuyển câu hỏi sang một nhà cung cấp khác khi lỗi. Khóa không đưa vào Git, APK hoặc web. Giữ AI_MODERATION_ENABLED=0 nếu chưa đồng ý gửi nội dung công khai của người dùng tới nhà cung cấp. Bật biến này có nghĩa chủ hệ thống cho phép phân tích nội dung công khai, cần thông báo điều này trong chính sách riêng tư trước khi dùng với người thật. AI vẫn chỉ gắn cờ, không xác nhận hay xử phạt.

Nếu chọn Gemini: `AI_PROVIDER=gemini`, `GEMINI_API_KEY=<khóa>`, `AI_MODEL=<mô hình hỗ trợ JSON>`. Tạo khóa trong [Google AI Studio](https://aistudio.google.com/apikey); xem [giá và điều kiện dữ liệu](https://ai.google.dev/gemini-api/docs/pricing). Không phải mọi tài khoản/vùng/mô hình đều dùng được Free tier.

Chatbot hiển thị tên nhà cung cấp đang chọn và yêu cầu người thuê bật **Cho phép tư vấn bằng Groq AI** (hoặc Gemini) trước khi gửi câu hỏi/lịch sử gần nhất và dữ liệu phòng công khai. Mặc định tắt; không gửi thông tin phiên, hồ sơ thuê hoặc hóa đơn riêng. Request mang nhà cung cấp đã đồng ý; nếu máy chủ đổi nhà cung cấp trong lúc màn hình đang mở, câu hỏi chỉ được xử lý bằng dữ liệu/FAQ cho đến khi người thuê mở lại màn hình và đồng ý. APK 1.0.7 trở về trước không được tự gửi câu hỏi sang Groq dù đã bật đồng ý Gemini.

Có che một số số điện thoại/email, nhưng không thể bảo đảm tự phát hiện mọi dữ liệu riêng tư người dùng nhập. Không nhập OTP, mật khẩu hoặc thông tin ngân hàng. Tối đa 6 tin lịch sử mỗi yêu cầu, 1.000 ký tự câu hỏi, 8 tin/phút và 60 tin/ngày/tài khoản. Xem [cách Groq xử lý dữ liệu](https://console.groq.com/docs/your-data) và các lựa chọn Data Controls của tài khoản.

Nhà cung cấp có thời hạn chờ 15 giây, giới hạn kích thước đáp án và kiểm tra JSON. Groq dùng JSON Schema strict; vẫn kiểm tra phía máy chủ rằng mã phòng chỉ lấy từ danh sách đã lọc. Chỉ lấy đáp án cuối, không đưa trường suy luận ra giao diện. Khóa luôn chỉ ở máy chủ. Nếu hết hạn mức/lỗi/JSON không hợp lệ, dùng quy tắc hoặc hướng dẫn/dữ liệu dự phòng, hiển thị rõ chế độ. `ai_error` chỉ chứa mã lỗi thuộc danh sách cố định, không có nội dung lỗi thô, URL chứa khóa hay khóa API.

Quét nền Groq nghỉ 15 giây sau mỗi công việc để dành hạn mức cho chatbot; nhiều nội dung có thể cần vài chục phút để hoàn tất. Các công việc chưa xử lý của cấu hình cũ được thay thế, bằng chứng đã duyệt được giữ nguyên. Kết quả dự phòng được lưu theo lần phân tích đó; sửa nội dung hoặc đổi cấu hình mô hình sẽ tạo lần phân tích mới, không tự nhân đôi số vi phạm.

## Vận hành và kiểm thử

Chạy Backend/app.py serve như cũ; lúc khởi động tự thêm 4 bảng `community_items`, `community_accounts`, `notifications`, `assistant_limits`, không xóa dữ liệu hiện có. Luồng nền được khởi động trong lệnh serve. Nếu tự nhúng create_app vào một WSGI runner khác, cần khởi động `app.extensions['community'].start()` một lần cho mỗi tiến trình. Việc nhận công việc có khóa giao dịch và mã nhận việc; công việc bị gián đoạn hơn 120 giây được nhận lại.

Kiểm thử trong database `tro_test_<ngẫu nhiên>` riêng: phân quyền, hộp thư riêng, chống trùng, giải trình, ngưỡng 24 giờ/7 ngày/30 ngày, xác nhận đồng thời, hết hạn/gỡ hạn chế, giữ truy cập hóa đơn, lọc phòng, đồng ý gửi AI, lỗi nhà cung cấp và chống chèn HTML. Không tạo vi phạm hoặc xử phạt tài khoản thật để thử trên database online.
