# Kế hoạch con · Nhiệm vụ hằng ngày và huy hiệu

> Theo mục 8, ý tưởng F của master plan Neuro Play. Đã chọn mẫu 1 cho Trang chủ và mẫu 3 cho Hồ sơ.

**Mục tiêu** — Người chơi thấy việc cần làm hôm nay trên Trang chủ và xem thành tích của mình trong Hồ sơ. Tiến độ thuộc về tài khoản và đồng nhất trên các thiết bị.

**Kiến trúc** — Node.js tổng hợp tiến độ từ kết quả có điểm đã xác thực trong MySQL. Flutter đọc kết quả qua API. Bản đầu suy ra huy hiệu từ lịch sử ván đã lưu, dùng được với dữ liệu hiện có đến migration 008.

## Quy tắc đề xuất

| Nhiệm vụ | Cách tính |
| --- | --- |
| Giải một ván Sudoku | Giải xong một ván chơi đơn do server tạo và nộp kết quả thành công. |
| Hoàn thành một ván Xếp hình hoặc Caro | Hoàn tất và lưu một ván Xếp hạng của một trong hai trò. Caro tính cả thắng, hòa và thua. |

- Mỗi nhiệm vụ có tiến độ `0/1` hoặc `1/1`. Ngày được xác định theo `game_sessions.finished_at` lúc máy chủ ghi nhận hoàn tất ván, theo giờ Việt Nam (UTC+7). Nộp lại cùng một `session_id` chỉ tính một lần. Ván bỏ dở, luyện tập cục bộ, Sudoku OCR, Rubik và thách đấu realtime nằm ngoài điều kiện hai nhiệm vụ.
- Một ngày hoàn thành ít nhất một nhiệm vụ được tính vào **Chuỗi chơi**. Nếu hôm nay chưa chơi thì chuỗi còn hiệu lực đến hết ngày, miễn hôm qua có hoàn thành nhiệm vụ. Sau một ngày bị bỏ lỡ, chuỗi bắt đầu lại ở lần hoàn thành tiếp theo.
- Cấp tự động ba huy hiệu từ lịch sử, gồm **Bắt đầu luyện tập** sau ngày hợp lệ đầu tiên, **3 ngày liên tiếp** và **7 ngày liên tiếp**. Huy hiệu đã đạt dựa trên chuỗi dài nhất, nên vẫn hiển thị khi chuỗi hiện tại bị đứt.
- **Điểm danh** tiếp tục là nơi nhận điểm dùng cho gợi ý. Nhiệm vụ và huy hiệu dùng tiến độ chơi, hiển thị độc lập với chuỗi điểm danh. Phần thưởng khi hoàn thành nhiệm vụ ở bản đầu là ghi nhận tiến độ và huy hiệu.

## Hạng mục triển khai sau khi chọn mẫu

- [x] **Tổng hợp MySQL.** Thêm `server/src/progress/query.ts` và `server/test/progress.test.mjs`. Tra `scores` theo tài khoản, nối `game_sessions` và `games`, lọc phiên đã hoàn tất, nhóm ngày Việt Nam và loại trò. Tính nhiệm vụ hôm nay, chuỗi hiện tại, chuỗi dài nhất và mốc huy hiệu từ các ngày có ít nhất một ván hợp lệ. Dùng mốc ngày của máy chủ; giữ timestamp UTC khi đọc và quy đổi một lần. Kiểm thử ranh giới 23:59:59/00:00, nộp trùng, hai trò trong một ngày, ván kéo qua ngày, ván cũ và chuỗi bị đứt.
- [x] **API riêng theo tài khoản.** Thêm `GET /api/practice/progress` trong `server/src/progress/router.ts` và gắn vào `server/src/app.ts` cùng middleware JWT hiện có. Trả `{ localDate, tasks, streak, longestStreak, badges, syncedAt }`. Mỗi nhiệm vụ có mã, số đã hoàn thành và mục tiêu. Mỗi huy hiệu có mã, tiến độ, mốc yêu cầu, trạng thái và ngày đạt nếu có. Kiểm tra yêu cầu thiếu phiên, tài khoản mới và hai tài khoản có lịch sử khác nhau. Kiểm tra song song hai yêu cầu đọc trong lúc lưu kết quả.
- [x] **Flutter.** Thêm model, API và trạng thái tải trong `app/lib/core/daily_progress.dart` bằng cấu hình HTTP và luồng làm mới phiên hiện có. Tích hợp `app/lib/game_home.dart` và `app/lib/scores/profile_pane.dart`. Trên Trang chủ hiển thị **Nhiệm vụ hôm nay**, tổng `0/2` đến `2/2`, và nút vào đúng trò/chế độ. Trên Hồ sơ hiển thị ba huy hiệu với tên, điều kiện và trạng thái **Đã đạt** hoặc **Chưa đạt**. Đọc progress bằng nhãn hỗ trợ TalkBack và vùng chạm tối thiểu 48 dp. Làm mới khi về từ màn chơi, quay lại ứng dụng hoặc qua ngày Việt Nam. Nếu tải thất bại trong phiên đang mở, hiển thị dữ liệu gần nhất của cùng tài khoản kèm thời điểm cập nhật và nút thử lại. Hủy kết quả yêu cầu cũ khi đăng xuất hoặc đổi tài khoản.
- [x] **Nghiệm thu.** Chạy `npm run build`, `npm test`, `dart analyze` và `flutter test`. Trên Android, dùng dữ liệu kiểm thử đối chiếu MySQL cho trạng thái `0/2 → 1/2 → 2/2` và mốc chuỗi 3/7 ngày. Kiểm tra cùng tài khoản trên hai thiết bị, đổi sang tài khoản khác, mất mạng và tải lại. Kiểm tra hoàn thành nhiệm vụ không làm phát sinh giao dịch điểm gợi ý, còn điểm danh tiếp tục cập nhật đúng qua luồng hiện tại.

## Mẫu giao diện để chọn

| Mẫu | Áp dụng cho Neuro Play | Ảnh tham khảo |
| --- | --- | --- |
| **1 · Duolingo Daily Quests** | Thẻ Trang chủ gọn với hai hàng nhiệm vụ. Mỗi hàng có icon trò chơi, mô tả và tiến độ; đủ mục tiêu thì hiện dấu tích và nhãn **Đã xong**. | [Ảnh tab Quests, xem điện thoại bên trái](https://storage.ghost.io/c/7a/33/7a33d0f4-927d-4fe8-a6bf-96131b5e76d4/content/images/2024/06/quests-leaderboards--1-.png) · [Bài gốc](https://blog.duolingo.com/time-spent-learning-well/) |
| **2 · Duolingo Modular** | Trang chủ chỉ đưa tóm tắt `1/2`; chạm mở bảng chi tiết với hai thẻ nhiệm vụ lớn, nút vào trò rõ hơn. | [Ảnh phương án Modular, xem điện thoại bên trái](https://storage.ghost.io/c/7a/33/7a33d0f4-927d-4fe8-a6bf-96131b5e76d4/content/images/2026/01/6.-Caption.-Modular_-card-based-flexible-layout-1.png) · [Bài gốc](https://blog.duolingo.com/core-tabs-redesign/) |
| **3 · Duolingo Achievements** | Bộ ba huy hiệu trong Hồ sơ. Chạm vào huy hiệu để xem mốc, ngày đạt hoặc còn bao nhiêu ngày. Dùng icon và màu riêng của Neuro Play theo [DESIGN.md](../DESIGN.md) và [STYLE.md](../STYLE.md). | [Ảnh trang thành tích, xem điện thoại bên phải](https://storage.ghost.io/c/7a/33/7a33d0f4-927d-4fe8-a6bf-96131b5e76d4/content/images/2023/12/before-after.png) · [Bài gốc](https://blog.duolingo.com/achievement-badges/) |

## Kết quả nghiệm thu

Ngày 05/12/2026, trên schema MySQL kiểm thử, tạo sáu ngày chơi lịch sử từ 29/11 đến 04/12. Ván Sudoku hoàn tất qua API và thử nộp lại, sau đó hoàn tất Caro Xếp hạng trực tiếp trên Android. Hai ván ngày 05/12 cho tiến độ `2/2` và thêm đúng một ngày vào chuỗi. Huy hiệu 3 ngày đạt ngày 01/12, huy hiệu 7 ngày đạt ngày 05/12.

Bản QA trên hai giả lập Android đọc cùng trạng thái `2/2` và chuỗi 7 ngày. Sau khi đổi sang tài khoản mới, Trang chủ hiển thị `0/2` và chuỗi 0 ngày. Khi mất kết nối, app hiện bản đồng bộ gần nhất cùng thời điểm cập nhật; nút tải lại khôi phục dữ liệu khi có mạng. Ván chơi không tạo giao dịch điểm, còn lần điểm danh có đúng một giao dịch cộng 10 điểm.
