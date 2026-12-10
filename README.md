# Neuro Play

Đồ án Lập trình thiết bị di động với Flutter, Node.js, Express, Socket.IO và MySQL.

## Chuyên đề Mô hình 3D trong Rubik

- [Slide thuyết trình Rubik 3D (PowerPoint)](docs/submission/rubik-3d/Rubik-3D-Neuro-Play-Android.pptx)
- [Hướng dẫn thực hành trên giả lập Android (Word)](docs/submission/rubik-3d/Huong-dan-thuc-hanh-Rubik-3D-Neuro-Play-Android.docx)
- Mã nguồn Rubik 3D gồm [phần Flutter](app/lib/games/rubik/) và [khung hiển thị bằng Three.js](app/assets/rubik/viewer.js).

## Chạy bản demo

Yêu cầu Node.js 24, Flutter 3.50.1, Android SDK với giả lập Android và MySQL 8.4.

Hoàn tất thiết lập MySQL và khóa ký JWT bên dưới trước khi khởi động API.

Mở PowerShell tại thư mục dự án để chạy API.

```powershell
cd server
npm.cmd ci
npm.cmd run dev
```

Trong PowerShell khác, kiểm tra API, mở giả lập và chạy app. Tên giả lập đã tạo trên máy này là `GameTriTue_API_36`.

```powershell
Invoke-RestMethod http://127.0.0.1:3000/health
cd app
flutter emulators --launch GameTriTue_API_36
flutter devices
flutter run -d <device-id>
```

`GET /health` trả HTTP 200 và `{"status":"ok"}` khi Express hoạt động. App Android debug gọi API qua `http://10.0.2.2:3000` trên giả lập. Giá trị này có thể đổi bằng `--dart-define=API_BASE_URL=http://<host>:3000`. Khi thử trên điện thoại thật, đặt `HOST=0.0.0.0` trong `server/.env` và dùng IP LAN của máy chạy API.

Trong app, chọn **Tạo tài khoản**, đăng nhập bằng email hoặc username, rồi đóng và mở lại app để thử khôi phục phiên. Nút **Đăng xuất** thu hồi phiên đang dùng. Các phiên trên thiết bị khác tiếp tục hoạt động.

Sau khi đăng nhập, mở **Sudoku** và chọn **Dễ**, **Vừa** hoặc **Khó**. Server xác nhận lượt nhập số và xóa, còn ghi chú nháp được giữ trên app. Khi giải xong, app tự nộp và hiển thị thời gian, số lỗi và điểm đã lưu. Nếu mất phản hồi, dùng **Thử lại** cho nước đi hoặc **Nộp lại** cho kết quả. Bàn đang mở giữ tiến độ khi app xuống nền. Khi rời bàn, lần mở tiếp theo sẽ tạo đề mới.

**Xếp hình** và **Cờ Caro** có chế độ **Xếp hạng** và **Luyện tập**. Chọn **Xếp hạng** để máy chủ xác nhận các nước đi và lưu kết quả sau ván. **Luyện tập** giữ gợi ý Xếp hình và hoàn tác Caro. Mở tab **Xếp hạng** để lọc điểm theo trò, mức chơi và thời gian, hoặc tab **Hồ sơ** để xem lịch sử và đăng xuất.

Vào **Trang chủ → Sudoku → Thách đấu 1 đấu 1** để mời theo tên tài khoản. Sau khi đối thủ chấp nhận, cả hai xác nhận sẵn sàng và giải cùng một đề. Nếu mất mạng, quay lại trong 45 giây kể từ lần máy chủ ghi nhận kết nối để tiếp tục bàn đang chơi. Kết quả thắng có dấu ✓ và kết quả thua có dấu ✕. ELO tăng hiển thị xanh lá với dấu cộng, ELO giảm hiển thị đỏ với dấu trừ. Xem ELO hiện tại trong **Sudoku** hoặc **Hồ sơ**. [Kế hoạch Tuần 9](docs/week-9-realtime-elo-plan.md)

Mở **Tin nhắn** trên thanh Trang chủ và chọn **Tin nhắn mới** để nhập tên tài khoản đối phương. Hộp thư hiện tin gần nhất, trạng thái online, giờ gửi và số tin chưa đọc. Mở cuộc trò chuyện để đọc tin. Nếu mất phản hồi khi gửi, dùng **Thử lại** trên tin đang chờ. [Kế hoạch Tuần 10](docs/week-10-realtime-chat-plan.md)

Mở **Cờ Caro → Đối kháng 1–1** để mời người chơi theo tên tài khoản. Xem ELO Caro trong sảnh hoặc ở **Xếp hạng → Cờ Caro → Đối kháng · ELO**. Chọn **Đấu máy** để xem bảng điểm của các ván chơi với máy.

Trong bàn Sudoku chơi đơn, chọn **Gợi ý · 5 điểm** để mở bước suy luận dưới lưới. Với bước chắc chắn, **Xem số** dùng cùng lượt đã mở. Nhận điểm ở **Trang chủ → Điểm danh** hoặc từ bảng điểm danh trong ván. Từ màn chọn độ khó, chọn **Quét đề Sudoku** để chụp hoặc chọn ảnh đề in 9×9, căn vùng cắt rồi sửa những ô cần kiểm tra. **Xem lời giải** chỉ mở khi đề có đúng một nghiệm. Ảnh được xử lý trên Android và đề chụp không ghi điểm. [Kế hoạch Tuần 11](docs/week-11-ai-coach-sudoku-ocr-plan.md)

Để bật diễn giải AI qua GroqCloud, thêm `COACH_LLM_KEY` vào `server/.env` rồi khởi động lại Node.js. Mặc định máy chủ dùng endpoint Chat Completions của GroqCloud với `openai/gpt-oss-20b`. Có thể đặt `COACH_LLM_MODEL` để đổi model hoặc cấu hình cả `COACH_LLM_URL` và `COACH_LLM_MODEL` cho một endpoint khác. Máy chủ gửi kỹ thuật và hai lựa chọn diễn giải tiếng Việt đã kiểm tra để mô hình chọn. Gợi ý dự phòng vẫn dùng được khi thiếu khóa hoặc dịch vụ gặp lỗi.

## MySQL

Mở MySQL client bằng tài khoản quản trị tại thư mục dự án. Tạo database `game_tri_tue` rồi nạp schema.

```sql
CREATE DATABASE IF NOT EXISTS game_tri_tue CHARACTER SET utf8mb4;
USE game_tri_tue;
SOURCE server/sql/001_initial.sql;
SOURCE server/sql/002_auth_sessions.sql;
SOURCE server/sql/003_sudoku_progress.sql;
SOURCE server/sql/004_ranked_games.sql;
SOURCE server/sql/005_realtime_matches.sql;
SOURCE server/sql/006_direct_chat.sql;
SOURCE server/sql/007_reward_events.sql;
SOURCE server/sql/008_caro_turns.sql;
SOURCE server/sql/009_rubik_ranked.sql;
SOURCE server/sql/010_friendships.sql;
SOURCE server/sql/011_caro_elo.sql;
SOURCE server/sql/012_profile_preferences.sql;
SOURCE server/sql/013_badges.sql;
SOURCE server/sql/014_badge_catalog_activation.sql;
SOURCE server/sql/015_badge_showcase.sql;
```

Lệnh `SOURCE` dùng đường dẫn tương đối với thư mục mở MySQL client. Tạo tài khoản ứng dụng với quyền `SELECT`, `INSERT`, `UPDATE`, `DELETE` trên database này. Sao chép `server/.env.example` thành `server/.env` nếu chưa có file cấu hình, rồi điền host, cổng và thông tin tài khoản. Kiểm tra kết nối và dữ liệu mẫu bằng `npm.cmd run db:check` trong `server/`.

Nếu nâng từ Tuần 8, nạp `005_realtime_matches.sql` bằng tài khoản quản trị trước khi khởi động máy chủ mới. Các tài khoản hiện có bắt đầu với ELO 1000. Với các bản cũ hơn, nạp mọi migration còn thiếu theo thứ tự. Đề Sudoku Tuần 3 vẫn tái tạo được và cần mở ván mới để nhận điểm. Lịch sử Xếp hình và Caro bắt đầu từ các ván Xếp hạng Tuần 6.

Khi nâng từ Tuần 9, nạp `006_direct_chat.sql` để tạo bảng hộp thư và tin nhắn.

Khi cập nhật bản có điểm danh, nạp `007_reward_events.sql` bằng tài khoản quản trị trước khi khởi động máy chủ.

Khi cập nhật bản Rubik Xếp hạng, nạp `009_rubik_ranked.sql` trước khi khởi động máy chủ. Nạp tiếp `010_friendships.sql` để bật Xếp hạng Bạn bè và `011_caro_elo.sql` để bật Caro đối kháng.

Hồ sơ đợt 2 cần `012_profile_preferences.sql` để lưu ảnh đại diện, mục tiêu tuần và quyền chia sẻ theo tài khoản.

Hệ thống huy hiệu cần `013_badges.sql` sau `012_profile_preferences.sql`. Dừng máy chủ cũ trước khi nạp migration. Khi khởi động lại, máy chủ sẽ khởi tạo huy hiệu từ lịch sử theo từng lô và lưu điểm tiếp tục. Các cấp đã đạt trước mốc khởi tạo được nhận tự động. XP huy hiệu được lưu riêng với số dư điểm dùng để mua gợi ý.

Nạp `014_badge_catalog_activation.sql` sau `013_badges.sql` để ghi lịch sử mục tiêu tuần và khởi tạo bốn huy hiệu bổ sung. Xem danh mục và lý do ẩn tại [Huy hiệu hiển thị trong Neuro Play](docs/badges-availability.md).

Nạp `015_badge_showcase.sql` sau `014_badge_catalog_activation.sql` để lưu tối đa ba huy hiệu trưng bày theo tài khoản. Hồ sơ và phòng đối kháng hiển thị cấp cao nhất đã mở khóa của từng huy hiệu được chọn.

Khi cập nhật bản xem lại Caro, nạp `008_caro_turns.sql` trước khi khởi động máy chủ. Các ván Caro xếp hạng có đủ lịch sử nước đi sẽ mở được từ **Hồ sơ → Lịch sử điểm**.

Tạo hai khóa khác nhau bằng cách chạy lệnh sau hai lần rồi điền vào `JWT_ACCESS_SECRET` và `JWT_REFRESH_SECRET` trong `server/.env`.

```powershell
node -p "require('node:crypto').randomBytes(32).toString('base64url')"
```

Trên máy Windows thiết lập cho đồ án, Flutter, Android SDK và MySQL nằm trong `E:\_HUTECH\game-puzzle-sdk`. Mở PowerShell mới để dùng PATH vừa cập nhật. MySQL dùng cổng `3307` và thư mục dữ liệu riêng trong `%LOCALAPPDATA%\GameTriTue\MySQL`.

Khi cần khởi động lại MySQL sau khi tắt máy, chạy lệnh sau trong PowerShell.

```powershell
$dbHome = 'E:/_HUTECH/game-puzzle-sdk/mysql-8.4.13-winx64'
$dbData = Join-Path $env:LOCALAPPDATA 'GameTriTue/MySQL/data'
& "$dbHome/bin/mysqld.exe" --no-defaults "--basedir=$dbHome" "--datadir=$dbData" --bind-address=127.0.0.1 --port=3307 --mysqlx=OFF --console
```

## Kiểm tra mã nguồn

Chạy `npm.cmd test` và `npm.cmd run build` trong `server/`. Để chạy `npm.cmd run test:auth`, `npm.cmd run test:matches` và `npm.cmd run test:chat`, cấu hình `AUTH_TEST_DB_NAME`, `AUTH_TEST_DB_USER`, `AUTH_TEST_DB_PASSWORD` và khi cần `AUTH_TEST_DB_HOST`, `AUTH_TEST_DB_PORT` trong `server/.env.auth-test`. Dùng schema thử nghiệm riêng có tên kết thúc bằng `_test` và nạp đủ migration bằng tài khoản quản trị trước khi chạy. Cấp thêm quyền `CREATE`, `REFERENCES` cho tài khoản test để bộ kiểm thử auth chạy lại các lệnh khởi tạo Tuần 1–6.

Chạy `flutter analyze` và `flutter test` trong `app/`. Xem [thiết kế Tuần 1](docs/week-1.md), [hợp đồng xác thực Tuần 2](docs/week-2-auth-plan.md), [kế hoạch Sudoku Tuần 3](docs/week-3-sudoku-plan.md), [chấm điểm Tuần 4](docs/week-4-sudoku-plan.md), [hai trò Tuần 5](docs/week-5-puzzle-caro-plan.md) và [xếp hạng Tuần 6](docs/week-6-leaderboard-plan.md).
