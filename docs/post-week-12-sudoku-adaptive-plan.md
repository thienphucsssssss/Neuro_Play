# Kế hoạch 1 · Độ khó thích ứng cho Sudoku

> Mẫu 1 đã được duyệt. Mốc đối chiếu mã là `4d4e21f` trên `codex/week-12-submission`.
> Khi triển khai, dùng `superpowers:executing-plans` và đánh dấu từng mục sau khi kiểm thử.

**Mục tiêu** — Đề xuất mức Dễ, Vừa hoặc Khó cho ván Sudoku chơi đơn tiếp theo và giải thích ngắn vì sao.

**Kiến trúc** — Node.js đọc thời gian và số lỗi do máy chủ lưu trong MySQL. Flutter hiển thị khuyến nghị trên màn **Chọn độ khó** và mở ván bằng API hiện tại khi người chơi chọn mức.

**Căn cứ** — Master plan mục 8, ý tưởng D. Dùng các quy tắc giao diện trong [DESIGN.md](../DESIGN.md) và [STYLE.md](../STYLE.md).

## Quy tắc đề xuất

- Lấy tối đa năm ván Sudoku chơi đơn đã hoàn thành trong 30 ngày gần nhất, theo `finished_at` rồi `session_id` giảm dần. Xét chuỗi cùng độ khó tính từ ván gần nhất. Đề chụp, thách đấu và ván bỏ dở đứng ngoài dữ liệu đề xuất.
- Tài khoản mới nhận **Dễ**. Có một hoặc hai ván liên tiếp cùng mức thì đề xuất giữ mức đó. Từ ba ván, nếu ít nhất hai phần ba số ván đạt nhóm **sẵn sàng** hoặc **cần luyện thêm**, đề xuất tăng hoặc giảm một bậc tương ứng. Các trường hợp khác giữ mức. Tại biên Dễ hoặc Khó, nếu quy tắc yêu cầu ra ngoài ba mức, trả lại mức hiện tại với lý do `steady`.
- Ngưỡng thời gian khởi điểm đề xuất là Dễ 6 phút, Vừa 10 phút, Khó 15 phút. Ván thuộc nhóm **sẵn sàng** khi thời gian không quá ngưỡng và có tối đa một lỗi. Ván thuộc nhóm **cần luyện thêm** khi thời gian quá gấp đôi ngưỡng hoặc có ít nhất ba lỗi. Đây là ngưỡng bản demo, có thể hiệu chỉnh bằng kết quả QA.
- Nút chơi mức đề xuất chỉ ảnh hưởng ván mới. Người chơi vẫn chọn được cả ba mức, và bảng điểm dùng độ khó thực tế của ván. MVP giữ **Thử thách hôm nay** ở mức Vừa để luồng Trang chủ tiếp tục có ý nghĩa riêng.

## Hướng giao diện đã duyệt

- **Mẫu 1 · Duolingo Practice.** Một thẻ gợi ý ở đầu màn, có mức hiện tại, lý do và nút **Chơi mức đề xuất**. Danh sách **Dễ · Vừa · Khó** bên dưới. [Ảnh trực tiếp](https://storage.ghost.io/c/7a/33/7a33d0f4-927d-4fe8-a6bf-96131b5e76d4/content/images/2026/02/practice-tab.png) · [Nguồn Duolingo](https://blog.duolingo.com/guide-to-duolingo-practice-hub/)
- **Mẫu 2 · Sudoku.com.** Ba mức trong cùng danh sách. Thêm nhãn **Đề xuất cho bạn** và một dòng lý do trong hàng được chọn. [Ảnh trực tiếp](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/ff/a7/61/ffa761ab-4b30-67bc-6bc9-db21e297c580/iPhone14ProMax_English__U0028U.S._U0029_04.png/1290x2796.png) · [Nguồn App Store](https://apps.apple.com/us/app/sudoku-com-number-games/id1193508329)

## Hạng mục triển khai

1. **Quy tắc và truy vấn.** Tạo `server/src/sudoku/recommendation.ts` và `server/test/sudoku-recommendation.test.mjs`. Kiểm thử tài khoản mới, ngưỡng chính xác, ba ván tốt, ba ván nhiều lỗi, đổi mức bằng tay, dữ liệu quá 30 ngày và giới hạn trên/dưới. Đọc `scores`, `game_sessions` và `games` bằng truy vấn tham số hóa theo tài khoản. Dùng số liệu đã lưu, không yêu cầu migration ở bản đầu.
2. **API.** Mở `GET /api/games/sudoku/recommendation` trong `server/src/sudoku/router.ts` với JWT hiện có. Phản hồi `{ difficulty, sampleCount, reason }`. `reason` nhận `new_player`, `learning`, `raise`, `lower` hoặc `steady`. Kiểm thử `401`, lịch sử hai tài khoản độc lập và dữ liệu từ thách đấu không tham gia tính mức. `npm.cmd run test:auth` bao gồm các ca tích hợp MySQL.
3. **Flutter.** Mở rộng `sudoku_api.dart`, `api_client.dart`, `sudoku_screen.dart`. Dùng màn đã chọn phía trên. Lấy lại mức khi mở màn chọn sau ván và chỉ nhận kết quả của phiên đăng nhập đang hiển thị. Khi API lỗi hoặc chậm, ba nút chọn mức vẫn dùng được. Dùng test widget cho tài khoản mới, nút đề xuất mở đúng mức, chọn tay khi API lỗi và thoát màn lúc đang tải.
4. **Nghiệm thu.** Chạy `npm.cmd test`, `npm.cmd run build`, `npm.cmd run test:auth`, `dart analyze` và `flutter test`. Trên Android, so đề xuất ở tài khoản mới với tài khoản có lịch sử thử, chơi bằng mức đề xuất và mức tự chọn rồi đối chiếu độ khó lưu trong MySQL.

## Kết quả kiểm thử

- Trên giả lập Android API 36, tài khoản chưa có điểm chơi đơn nhận mức Dễ và mở ván qua nút đề xuất. Tài khoản có ba ván Dễ hoàn tất không lỗi nhận mức Vừa và mở ván Khó khi chọn thủ công. Ba ván hoàn tất và độ khó của hai ván mở qua ứng dụng khớp với MySQL.
- AI Coach đã qua kiểm thử cấu hình mặc định GroqCloud bằng phản hồi mô phỏng và hiển thị gợi ý dự phòng trên Android. Lần chạy này chưa có khóa để kiểm thử cuộc gọi GroqCloud thật.

## Phần nghiệm thu AI Coach và camera đã có

- Thêm `COACH_LLM_KEY` từ GroqCloud vào `server/.env` và khởi động lại API. Máy chủ mặc định dùng `https://api.groq.com/openai/v1/chat/completions` và model `openai/gpt-oss-20b`. Có thể đặt `COACH_LLM_URL` và `COACH_LLM_MODEL` để ghi đè cấu hình. [Tương thích API Groq](https://console.groq.com/docs/openai) · [GPT OSS 20B](https://console.groq.com/docs/model/openai/gpt-oss-20b)
- Khi có khóa tại máy, thử một ván Sudoku với gợi ý hợp lệ, xác nhận server trả `source=ai` và thử lại khi dịch vụ lỗi để xác nhận đường dự phòng. Model hiện chỉ chọn một trong hai cách diễn giải tiếng Việt đã duyệt. Độ khó thích ứng dùng quy tắc độc lập với dịch vụ này.
- Khi có Android thật, chạy lại các ca chụp đề giấy Sudoku và quét khối Rubik thật theo [checklist Tuần 12](week-12-submission-plan.md) và [tài liệu quét Rubik](rubik-scan-solve.md).
