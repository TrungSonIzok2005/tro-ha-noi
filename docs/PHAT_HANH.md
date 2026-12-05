# Đưa Trọ Hà Nội lên Google Play và App Store

Cập nhật ngày 04/12/2026. Bản trình diễn đã có máy chủ HTTPS và database cloud;
ứng dụng chưa sẵn sàng gửi duyệt lên cửa hàng. Chưa có tài khoản nhà phát triển hoặc bản iOS đã kiểm thử.

## 1. Đăng ký tài khoản do bạn sở hữu

- Google Play Console: phí đăng ký 25 USD một lần; hoàn tất xác minh danh tính và thiết bị theo Console.
  [Hướng dẫn chính thức](https://support.google.com/googleplay/android-developer/answer/6112435?hl=en).
- Apple Developer Program: 99 USD/năm, giá địa phương có thể khác. Chọn cá nhân hoặc tổ chức theo đơn vị phát hành thực tế.
  [Đăng ký Apple](https://developer.apple.com/help/account/membership/program-enrollment).
- Chuẩn bị email hỗ trợ công khai, tên nhà phát hành và thiết bị Android thật.
- Cần máy Mac hoặc môi trường build macOS, cùng iPhone để kiểm thử iOS.
- Tự nhập giấy tờ, mật khẩu và thông tin thanh toán trên trang chính thức; không lưu chúng trong repository.

Google yêu cầu tài khoản cá nhân mới chạy closed testing với ít nhất 12 người tham gia
liên tục 14 ngày trước khi xin quyền production. Đủ thời gian chưa đồng nghĩa tự động được duyệt.
[Yêu cầu thử nghiệm](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en).

## 2. Đưa Backend và MySQL lên máy chủ

Chuẩn bị tên miền và máy chủ có thể chạy Python, MySQL, reverse proxy và HTTPS.
Tách môi trường thử nghiệm khỏi dữ liệu vận hành chính thức. Bản trình diễn hiện dùng Render + TiDB Starter,
chi tiết cấu hình đang hoạt động ở cuối tài liệu; không cần mua dịch vụ để dùng bản demo trong hạn mức miễn phí.

1. Tạo database và tài khoản MySQL riêng cho production, không dùng mật khẩu demo.
2. Triển khai `Backend/`, `Database/schema.sql`, cài thư viện từ `Backend/requirements.txt`.
3. Tạo `Backend/.env` trên máy chủ từ `.env.example`; không sao chép tài khoản kiểm thử vào production.
4. Chạy API bằng process manager, reverse proxy HTTPS tới cổng API nội bộ.
5. Giữ MySQL trong mạng riêng; bật sao lưu và thử khôi phục, theo dõi lỗi và tự khởi động lại dịch vụ.
6. Kiểm tra `/health` qua HTTPS từ mạng di động, không chỉ trên Wi-Fi của máy phát triển.
7. Tạo tài khoản riêng cho người kiểm thử và người xét duyệt; không đưa bộ mật khẩu demo công khai lên production.

Địa chỉ `10.0.2.2`, `localhost` và IP LAN hiện tại chỉ phục vụ phát triển.

## 3. Hoàn thiện các phần còn thiếu trong ứng dụng

| Hạng mục | Hiện trạng / việc cần làm |
| --- | --- |
| Xóa tài khoản | Chưa có. Thêm luồng trong app; xử lý dữ liệu liên quan và thu hồi phiên. Google còn yêu cầu đường dẫn web để yêu cầu xóa. |
| Quyền riêng tư | Chưa có trang công khai; mô tả đúng dữ liệu thu thập, mục đích, lưu trữ, xóa và đầu mối liên hệ. |
| Điều khoản và kiểm duyệt | Đã có báo cáo phòng, duyệt tin, admin ẩn đánh giá/khóa người dùng; còn cần quy tắc nội dung, báo cáo nội dung đánh giá và chặn người dùng phù hợp. |
| Nội dung thực tế | Hiện có minh họa và demo; chuẩn bị phòng và ảnh được phép sử dụng, rà soát upload ảnh trước khi vận hành. |
| Khôi phục tài khoản | Nên bổ sung quên mật khẩu và xác minh email; hiện chỉ có đổi mật khẩu sau đăng nhập. |
| Cấu hình máy chủ | Bản cửa hàng phải trỏ sẵn tới API HTTPS; rà soát loại bỏ cấu hình máy chủ phát triển khỏi trải nghiệm người dùng. |
| Bộ nhận diện | Rà soát icon launcher, tên app, ảnh chụp thật và mô tả các tính năng đang hoạt động. |
| Khai báo dữ liệu | Điền Data safety và App Privacy theo mã nguồn, thư viện, logging và hạ tầng thực tế. |
| Kiểm thử | Test trên thiết bị thật: đăng ký, 3 vai trò, lỗi mạng, đặt lịch, báo cáo, xóa tài khoản và nâng cấp phiên bản. |

Nguồn: [Google — xóa tài khoản](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en),
[Apple — yêu cầu xét duyệt và nội dung người dùng](https://developer.apple.com/app-store/review/guidelines/).
Đây là các khoảng trống đã xác định; không phải cam kết cửa hàng sẽ chấp thuận sau khi hoàn thành danh sách.

## 4. Chuẩn bị ký và build Android

Đã thay cấu hình ký debug cho release bằng upload key riêng. `flutter run` chế độ debug vẫn dùng bình thường.
ID hiện tại: `vn.trohanoi.tro_hanoi`. Chốt ID trước khi tạo ứng dụng và tải bản đầu lên Console.
Đã tạo khóa ký release cục bộ tại `Frontend/android/upload-keystore.jks`, alias `upload`;
cấu hình và mật khẩu nằm trong `Frontend/android/key.properties`. Các file này bị loại khỏi Git.
Giữ bản sao lưu riêng để ký các lần cập nhật sau. Chưa build AAB hoặc gửi lên cửa hàng.

Tạo khóa một lần trong PowerShell từ thư mục gốc (nếu chưa có khóa):

```powershell
cd C:\Users\ADMIN\DACN
& 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe' -genkeypair -v -keystore Frontend/android/upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
Copy-Item Frontend/android/key.properties.example Frontend/android/key.properties
```

Nhập mật khẩu trực tiếp khi `keytool` hỏi. Điền cùng mật khẩu và alias vào `key.properties`;
ví dụ dùng `storeFile=upload-keystore.jks`. Dùng dấu `/` nếu điền đường dẫn tuyệt đối Windows.
Sao lưu khóa và mật khẩu ở nơi riêng; `.gitignore` đã loại các file này khỏi Git.
Không chạy lại bước sao chép đè lên cấu hình ký đã điền.

Kiểm tra đầu vào trước khi có server (sẽ liệt kê phần còn thiếu):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/build-release.ps1 -CheckOnly
```

Sau khi API HTTPS hoạt động và có khóa, thay địa chỉ ví dụ bằng địa chỉ thật:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/build-release.ps1 -ApiUrl https://api.ten-mien-cua-ban.vn
```

Script kiểm tra `/health`, chạy analyze/test rồi build AAB.
File kết quả: `Frontend/build/app/outputs/bundle/release/app-release.aab`.
`-CheckOnly` chỉ kiểm tra đầu vào cục bộ; không xác nhận API hoạt động, khóa hợp lệ hay đủ điều kiện xét duyệt.

### APK Android để chia sẻ trực tiếp

Build APK universal có chữ ký release và API online, từ thư mục gốc:

```powershell
cd Frontend
..\.tools\flutter\bin\flutter.bat build apk --release --dart-define=API_URL=https://tro-ha-noi.onrender.com
```

APK gốc: `Frontend/build/app/outputs/flutter-apk/app-release.apk`.
Bản đặt tên để chia sẻ: `PhatHanh/Tro-Ha-Noi-1.0.6.apk`, phiên bản 1.0.6+7.
Hỗ trợ Android 7.0 trở lên, có armv7, arm64 và x86_64; cần Internet để sử dụng.
Chỉ gửi file `.apk`, không gửi khóa ký, file mật khẩu hoặc cấu hình database.
Bản release dùng chữ ký khác bản debug đã cài trên LDPlayer, nên không cài đè trực tiếp lên bản debug.
Nếu chuyển thiết bị đã cài debug sang release, cần gỡ debug trước; thao tác đó xóa dữ liệu app trên thiết bị,
không xóa dữ liệu tài khoản trên cloud. Không tự gỡ bản debug đang dùng trên LDPlayer.

Ứng dụng mới hiện cần target API 36 trở lên; kiểm tra artifact thực tế trước khi upload.
Project lấy SDK từ Flutter. [Google — target API](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en).
Ký và AAB theo [hướng dẫn Flutter](https://docs.flutter.dev/deployment/android).

Trong Play Console: tạo app → hoàn thiện App content, quyền truy cập cho reviewer, Data safety,
phân loại tuổi và store listing → internal testing → closed testing nếu áp dụng → xin production.
Bật Play App Signing khi cấu hình phát hành. Mỗi lần upload tăng build number trong `pubspec.yaml`.

## 5. Chuẩn bị iOS trên Mac

Bundle ID đang cấu hình: `vn.trohanoi.troHanoi`; chưa xác minh tính khả dụng trong tài khoản Apple.
Không cần giống ID Android. Chốt ID và chọn Apple signing team trong Xcode.

Yêu cầu upload hiện tại: Xcode 26 trở lên với iOS 26 SDK trở lên.
[Yêu cầu Apple](https://developer.apple.com/news/upcoming-requirements/).

Trên Mac, cài Flutter và Xcode phù hợp, lấy mã nguồn rồi chạy trong `Frontend`:

```sh
flutter pub get
open ios/Runner.xcworkspace
# Chon Team va kiem tra Signing & Capabilities trong Xcode truoc.
flutter build ipa --release --dart-define=API_URL=https://api.ten-mien-cua-ban.vn
```

Tạo app trong App Store Connect, tải bản build đã ký bằng công cụ của Apple,
kiểm thử qua TestFlight, điền App Privacy, hỗ trợ, mô tả, ảnh chụp, phân loại tuổi,
tài khoản reviewer và ghi chú cách sử dụng trước khi gửi App Review.
Rà soát privacy manifest của ứng dụng/thư viện khi archive và validate trên Xcode.
Windows hiện tại chưa build hoặc xác nhận được IPA.

## Trạng thái bước đầu

- Đã kiểm tra cấu hình và lập danh sách phần còn thiếu.
- Đã chuẩn bị cấu hình Android release signing và script build AAB với API HTTPS.
- Chưa đăng ký/mua tài khoản, thuê hosting, triển khai công khai hoặc gửi app lên cửa hàng.
- Chưa triển khai các chức năng còn thiếu trong mục 3.

Bước tiếp theo: đăng ký Play Console; chọn hạ tầng để triển khai Backend/MySQL/HTTPS;
đồng thời hoàn thiện xóa tài khoản và chính sách/nội dung trong app trước đợt thử nghiệm công khai.

## Render + Aiven: web miễn phí, MySQL có phí

Cập nhật ngày 04/12/2026: hướng dẫn trước đã dựa trên trang Aiven Free cũ.
Aiven ngừng cho tạo MySQL Free từ 06/11/2026, và ngừng toàn bộ gói MySQL Free ngày 21/12/2026.
Vì vậy phương án Render + Aiven dưới đây KHÔNG còn là phương án miễn phí toàn bộ.
Chưa triển khai lên tài khoản trực tuyến hoặc chuyển dữ liệu ứng dụng lên cloud.
[Thông báo chính thức của Aiven](https://aiven.io/docs/products/mysql/howto/mysql-free-tier-migration-options).
Render phục vụ Backend và `Frontend/Web` cùng một địa chỉ HTTPS `*.onrender.com`.
Aiven lưu MySQL độc lập với máy tính cá nhân. Đây là tên miền phụ do Render cấp;
không cần mua tên miền riêng để dùng thử. Tên chính xác phụ thuộc tên còn trống khi tạo dịch vụ.

Gói Render Free ngủ sau 15 phút không có truy cập; lần mở lại có thể mất khoảng một phút.
App đang có timeout 20 giây: khi dịch vụ vừa ngủ, mở `/health` trên trình duyệt và chờ hoạt động
rồi thử app lại. Không dùng phương án này như cam kết vận hành ổn định 24/7 cho thanh toán thực tế.
Aiven MySQL hiện cần chọn gói trả phí hoặc dùng tín dụng dùng thử có thời hạn.
Không xem tín dụng dùng thử là một gói miễn phí lâu dài.

### 1. Chuẩn bị tài khoản và database

1. Đăng ký [Render](https://dashboard.render.com/) và [Aiven](https://console.aiven.io/)
   bằng tài khoản của bạn. Tự thực hiện đăng nhập/xác minh; không gửi mật khẩu hay token trong chat.
2. Chỉ tạo MySQL tại Aiven nếu đã chọn phương án có phí và kiểm tra rõ gói/giá trong Console. Ghi lại host, port,
   tên database (`defaultdb` nếu dùng mặc định), user và password; tải CA certificate.
3. Tại Render, tạo **Environment Group** tên `tro-hanoi-mysql`, điền:

   | Biến | Giá trị |
   | --- | --- |
   | `MYSQL_HOST` | Host MySQL được Aiven cấp |
   | `MYSQL_PORT` | Port Aiven cấp, không mặc định đoán là 3306 |
   | `MYSQL_DATABASE` | Database đã tồn tại trên Aiven, ví dụ `defaultdb` |
   | `MYSQL_USER` | User MySQL của Aiven |
   | `MYSQL_PASSWORD` | Mật khẩu MySQL của Aiven |

4. Trong cùng Environment Group, thêm **Secret File** tên `mysql-ca.pem`, nội dung là CA
   certificate của Aiven. Blueprint sẽ dùng `/etc/secrets/mysql-ca.pem` để xác minh TLS và hostname.

### 2. Đưa mã nguồn lên và triển khai

1. Tạo repository GitHub riêng tư. Đưa mã nguồn lên, giữ nguyên cấu trúc thư mục gốc.
   Cần có `Backend/`, `Database/schema.sql`, `Frontend/Web/`, `.python-version` và `render.yaml`.
   Không đưa `.env`, database thật, SDK, `.venv`, build APK hoặc khóa ký lên repository.
2. Tại Render, **New → Blueprint** → kết nối đúng repository → dùng `render.yaml`.
   Kiểm tra dịch vụ có **plan: free**. Environment Group cần tồn tại trước khi tạo Blueprint.
3. Backend tự tạo các bảng còn thiếu trong database Aiven đã chọn. Không tự nhập dữ liệu máy cá nhân
   và không tự tạo tài khoản admin/demo. Chỉ đưa dữ liệu thật lên sau khi đã chọn rõ dữ liệu cần chuyển.
4. Sau khi deploy, kiểm tra `https://<ten-duoc-cap>.onrender.com/health` trả database `mysql`,
   rồi mở `/web/`. Đăng nhập quản trị cần tạo tài khoản admin riêng trong database cloud trước.

Khi cần tạo admin, có thể dùng CLI `Backend/app.py create-admin` từ máy cá nhân với các biến MySQL
của cloud và CA đã tải; tránh chạy nhầm cấu hình database local. Không dùng mật khẩu demo công khai.
Free Render không cung cấp shell/one-off jobs nên không dựa vào chức năng đó để khởi tạo tài khoản.

### 3. Kết nối app

Sau khi URL thật hoạt động, dùng mục cấu hình kết nối trong app để thử API HTTPS, hoặc build lại:

```powershell
cd Frontend
flutter build apk --debug --dart-define=API_URL=https://<ten-duoc-cap>.onrender.com
```

Các giá trị trong dấu `<...>` là ví dụ cần thay. Bản release vẫn cần khóa ký như mục 4.
Khi Backend và MySQL đã chạy trên cloud, không cần bật máy tính cá nhân để phục vụ app/web.
QR nhận tiền hiện lưu trong MySQL nên không phụ thuộc ổ đĩa tạm của Render.

Nguồn: [Render Free](https://render.com/docs/free),
[Render – URL và triển khai](https://render.com/docs/your-first-deploy),
[Render – biến môi trường và secret files](https://render.com/docs/configure-environment-variables),
[Aiven – ngừng MySQL Free](https://aiven.io/docs/products/mysql/howto/mysql-free-tier-migration-options).

### Lựa chọn miễn phí cần đánh giá riêng

[TiDB Cloud Starter](https://docs.pingcap.com/tidbcloud/select-cluster-tier/) có chế độ tương thích MySQL
và hạn mức miễn phí hàng tháng. TiDB không phải MySQL Server; cần được đồng ý chọn hệ này và chạy
kiểm thử schema, ràng buộc, khóa giao dịch và thanh toán trước khi thay kết nối cloud.
MySQL local vẫn được giữ nguyên. Kết nối cloud sử dụng TiDB Starter và cấu hình riêng.

## Đã triển khai: Render + TiDB Cloud Starter

Người dùng đã đồng ý dùng hệ tương thích MySQL để triển khai miễn phí. Cấu hình `render.yaml`
hiện dành cho TiDB Cloud Starter; phần Aiven phía trên chỉ còn tham khảo cho phương án có phí.
Ngày 04/12/2026 đã tạo schema cloud `tro_hanoi` với 17 bảng, xác minh TLS và chạy thành công
7 kiểm thử trên các database TiDB tạm riêng: đăng ký/đăng nhập, phân quyền phòng, khóa giao dịch,
liên kết người thuê và xác nhận chuyển khoản. Các database thử được dọn sau kiểm thử.
Địa chỉ online: https://tro-ha-noi.onrender.com, web tại `/web/`, quản trị tại `/web/admin/`,
chủ trọ tại `/web/landlord/`. `/health` đã trả HTTP 200 với `status: ok`, `database: tidb`.
Đã kiểm tra đăng nhập 5 tài khoản qua HTTPS, đăng nhập web quản trị/chủ trọ, chặn truy cập sai vai trò,
giao diện web ở chiều rộng 390px và app Android trên LDPlayer. App hiển thị 3 hóa đơn riêng của sinh viên.
Cloud có 5 tài khoản, 14 phòng demo, 8 đánh giá, 2 lượt thuê, 3 người ở, 6 hóa đơn và 4 phiếu thu.
Mật khẩu cloud được tạo ngẫu nhiên, khác mật khẩu demo local; chỉ lưu ở
`Database/data/cloud-demo-accounts.json` trên máy phát triển, không đưa lên GitHub.
Không có QR ngân hàng thật trong bộ demo. Dữ liệu local vẫn giữ nguyên.

APK Android thử nghiệm phiên bản 1.0.6+7 trên LDPlayer dùng API HTTPS trên thiết bị.
Credit cuối web áp dụng cho trang đăng nhập và hai khu vực quản lý. App có nút thông tin ở góc trên
bên phải màn hình đăng nhập và thẻ Đội ngũ phát triển ở trang Cá nhân, dùng chung nội dung trong
`Frontend/lib/development_credits.dart`.
File APK: `Frontend/build/app/outputs/flutter-apk/app-debug.apk`. Đây là bản debug để trình diễn,
chưa phải bản ký phát hành để gửi lên Google Play. Build lại cùng cấu hình từ thư mục `Frontend`:

```powershell
..\.tools\flutter\bin\flutter.bat build apk --debug --dart-define=API_URL=https://tro-ha-noi.onrender.com
```

Thiết bị đã lưu API cũ cần vào **Cấu hình kết nối** để đổi sang URL HTTPS ở trên; build flag chỉ
đặt giá trị mặc định cho thiết bị chưa có cấu hình. LDPlayer hiện tại đã được chuyển sang cloud.
Backend online và database cloud không phụ thuộc VS Code hoặc máy chủ local.
Chưa thực hiện kiểm tra khi tắt hẳn máy tính hoặc từ mạng di động.

1. Đăng nhập [TiDB Cloud](https://tidbcloud.com/) bằng GitHub. Tạo **Starter**, chọn
   **MySQL-compatible**, chọn gói trong hạn mức miễn phí và không bật chi tiêu trả phí.
   Đặt tên `tro-hanoi`; chọn Singapore nếu giao diện có và nằm trong lựa chọn miễn phí.
2. Trong **Connect**, lấy host, port, user; tạo mật khẩu trực tiếp trên giao diện.
   Database ứng dụng là `tro_hanoi`. Không gửi mật khẩu hay URL chứa mật khẩu trong chat.
3. Copy `Backend/.env.cloud.example` thành `Backend/.env.cloud` (đã được Git bỏ qua), điền
   các thông số vào file local này. Giữ `MYSQL_SSL=1`. Không thay `Backend/.env` đang phục vụ app local.
4. Kiểm tra kết nối từ thư mục gốc:

   ```powershell
   Backend\.venv\Scripts\python Backend\check_cloud.py --env-file Backend/.env.cloud
   ```

   Script chỉ đọc cấu hình và kiểm tra kết nối; không nhập dữ liệu, không tạo bảng khi chưa có cờ.
   TLS xác minh CA của hệ điều hành và hostname. Nếu TiDB chưa bật CHECK constraints, chạy
   `SET GLOBAL tidb_enable_check_constraint=ON;` trong SQL Editor của cluster rồi kiểm tra lại.
   Không bỏ các ràng buộc để ép deploy nếu tài khoản/cluster không hỗ trợ; cần xem lỗi và điều chỉnh.
   Nếu database chưa tồn tại, thêm `--create-database --initialize` để tạo database ứng dụng và
   các bảng còn thiếu; lệnh không thay thế hoặc xóa database đã có.
5. Sau khi kiểm tra, khởi tạo schema và admin riêng (nhập mật khẩu trực tiếp trong terminal):

   ```powershell
   Backend\.venv\Scripts\python Backend\check_cloud.py --env-file Backend/.env.cloud --create-admin
   ```

   Cần chạy kiểm thử schema, CRUD, khóa giao dịch và ghi nhận thanh toán trên database thử riêng
   trước khi nhập dữ liệu local hoặc đưa vào sử dụng. Chưa khẳng định tương thích chỉ từ việc kết nối thành công.
6. Đưa source lên GitHub riêng tư, vào Render **New → Blueprint** và chọn `render.yaml`.
   File này khai báo **plan: free**, bind `0.0.0.0:$PORT`, không cần Environment Group Aiven nữa.
   Nhập host, port, database, user, password của TiDB trong Dashboard; `MYSQL_SSL=1` đã được cấu hình.
7. Khi `/health` trả `status: ok`, `database: tidb`, mở `/web/` để kiểm tra.
   App và web chờ tối đa 90 giây cho yêu cầu tới `*.onrender.com` để chịu được thời gian thức dậy của gói Free;
   kết nối khác giữ timeout 20 giây. Build lại app với URL HTTPS thật và cài cập nhật lên LDPlayer/điện thoại.
8. Thử bằng mạng di động và khi tắt Backend local để xác nhận hoạt động độc lập với máy cá nhân.

Nguồn: [TiDB Starter và hạn mức](https://docs.pingcap.com/tidbcloud/select-cluster-tier/),
[TLS của TiDB Starter](https://docs.pingcap.com/tidbcloud/secure-connections-to-serverless-clusters/),
[CHECK constraints](https://docs.pingcap.com/tidb/stable/constraints/).

## Nhập tiếng Việt trên Android và LDPlayer (1.0.9+10)

Các ô tên, tìm kiếm, địa chỉ, đánh giá, ghi chú và tư vấn gửi gợi ý ngôn ngữ
`vi-VN` cho bàn phím Android và tắt tự sửa từ. Vẫn cho phép gợi ý để bàn phím
tiếp tục ghép dấu Telex/VNI; không có bộ chuyển Telex thứ hai trong ứng dụng.
Không sửa `controller.text`, vùng composing hoặc vị trí con trỏ khi người dùng đang gõ.

Kiểm thử Flutter mô phỏng ghép dấu, thay từ giữa câu và giữ con trỏ cho đăng ký,
tìm tòa nhà (qua debounce) và chatbot. Thử truyền Unicode vào chatbot LDPlayer
nhận đúng cả câu có dấu. Các phép thử này chưa chứng minh hết lỗi trên bàn phím
thật; cần thử gõ trực tiếp với bàn phím đang gặp lỗi sau khi cài bản mới.

- Điện thoại: chọn **Tiếng Việt → Telex/VNI** trong Gboard, Samsung Keyboard
  hoặc Laban Key. Thử gõ cùng câu trong ứng dụng Ghi chú để đối chiếu.
- LDPlayer: UniKey trên Windows và bàn phím trong Android là hai đường nhập khác
  nhau. Nếu gõ qua UniKey bị mất chữ, thử bàn phím tiếng Việt Android trong LD
  (cài qua Google Play) và chuyển UniKey Windows sang **E** khi dùng đường nhập đó.
  Không đồng thời dùng hai bộ ghép dấu cho cùng một lần nhập.
- Khi còn lỗi, ghi lại tên/phiên bản bàn phím, model/Android, ô nhập và một đoạn
  quay ngắn lúc gõ; tránh quay mật khẩu, OTP hoặc dữ liệu riêng.

Tham khảo: [gợi ý ngôn ngữ bàn phím Flutter](https://api.flutter.dev/flutter/material/TextField/hintLocales.html),
[thiết lập Gboard](https://support.google.com/gboard/answer/6380730?hl=vi),
[UniKey dành cho Windows](https://www.unikey.org/en/).

Đã xác nhận trường hợp UniKey → LDPlayer trên máy phát triển: bật **Luôn sử dụng
clipboard cho Unicode**, khởi động lại UniKey rồi xóa từ cũ và gõ lại đã hết lỗi.
Thiết lập này thuộc UniKey trên Windows, không nằm trong APK. LDPlayer hiện tại
tự giữ Player Input Method, nên việc cài Gboard không đủ để chuyển bàn phím.

## Giao diện và hiệu năng 1.1.0+11

- App: thẻ tòa nhà gọn, giá và phòng trống nổi bật, nút tư vấn thẳng với vùng nội dung
  trên màn hình rộng; theme dùng chung ở các vai trò. Hình minh họa được tách vùng vẽ.
- Danh sách phòng/tòa nhà có cache theo dữ liệu và bộ lọc. Đổi dữ liệu, tiêu chí lọc
  hoặc sắp xếp sẽ tính lại. Lịch hẹn, tài khoản, đánh giá và báo cáo dựng từng mục
  khi cuộn, thay cho một cột chứa toàn bộ bản ghi.
- Web: menu xanh đậm có cuộn trên màn hình thấp, bảng và thẻ gọn hơn, bỏ blur nền
  hộp thoại, không tải font/ảnh ngoài hoặc framework giao diện mới. Tôn trọng
  `prefers-reduced-motion`; bảng rộng có hướng dẫn vuốt trên điện thoại.
- Tìm kiếm web chờ 160 ms sau lần nhập cuối, giữ nguyên phần tử input và chỉ thay
  kết quả; không dựng lại ô đang ghép dấu. Dùng lại bộ định dạng tiền/ngày, cache
  nội dung tìm kiếm, nhóm phòng theo tầng một lần và tra lượt thuê qua tập ID.

Kiểm chứng trên môi trường phát triển:

- 14 luồng trình duyệt với database thử riêng; màn hình 320 px, laptop 1366×650,
  desktop 1440 px và chế độ giảm chuyển động. Không nới CSP hoặc quyền theo vai trò.
- Dữ liệu giả lập 2.000 phòng, CPU Chrome chậm 6 lần: từ lúc điền tìm kiếm đến
  kết quả khoảng **0,4–0,5 giây** trong các lần chạy (gồm debounce và thao tác kiểm thử),
  8 dòng mỗi trang, còn 1 dòng sau lọc, dưới 250 phần tử DOM, không gọi lại API
  phòng trong lúc gõ. Thời gian thực tế dao động theo máy và tải hệ thống.
  Kết quả thô: `Frontend/build/web-qa/refined-performance.json` (không đưa lên Git).
- 32 kiểm thử Flutter: thử thẻ ở 320/390/760 px, cỡ chữ 100% và 160%; 1.000 lịch hẹn vẫn
  dựng dưới 12 thẻ trong phép thử cuộn và chỉ tải lịch hẹn một lần. Giữ kiểm thử IME.
- LDPlayer: cài đè bản debug để giữ phiên; xem giao diện ngang 1600×900 và mô phỏng
  màn hình dọc, cuộn danh sách, không ghi nhận lỗi Flutter/overflow trong lần kiểm tra.

APK chia sẻ vẫn là bản release phổ quát, Android 7.0+ (API 24), ARM 32/64-bit và
x86_64, cùng khóa ký cũ. Chưa đo FPS/RAM trên điện thoại cấu hình thấp thật, vì vậy
các phép thử trên không bảo đảm mượt trên mọi thiết bị. Thời gian thức dậy Render Free
và tốc độ mạng vẫn ảnh hưởng tải dữ liệu; không đánh đồng với tốc độ vẽ giao diện.
