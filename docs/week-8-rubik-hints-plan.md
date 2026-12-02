# Neuro Play · Kế hoạch Tuần 8

## Mục tiêu và mốc bắt đầu

Hoàn thành mục **gợi ý giải** trong mục 7.5 và 9 của master plan. Người chơi có thể tạo một thế xáo trộn trên khối 3D trong app, xoay vài nước, xin gợi ý cho thế hiện tại và chọn áp dụng một nước hoặc xem lời giải đầy đủ. Mốc bắt đầu là `develop` và tag `week-7` tại `71bd03b`.

## Đối chiếu với Tuần 7

| Yêu cầu | Đã có tại `week-7` | Việc Tuần 8 |
| --- | --- | --- |
| Mô hình 54 ô và các nước xoay | `CubeState` và `CubeMove` biểu diễn Kociemba, hỗ trợ 18 nước và có test nghịch đảo. | Dùng lại mô hình để tạo thế xáo trộn và lưu các nước người chơi đã đánh. |
| Chơi trực tiếp trên khối 3D | WebView hiển thị khối, kéo để xoay góc nhìn và diễn hoạt nước do Flutter gửi. Màn mở khối hiện có quét camera và nhập tay. | Thêm màn **Luyện tập 3×3**, thao tác xoay bằng nút và kéo trên mặt khối. |
| Kiểm tra và giải trạng thái thật | App kiểm tra số màu và tâm. `POST /api/games/rubik/solve` dùng JWT. Worker khởi tạo bảng tra `@turnwise/cube-solver`, kiểm tra cấu trúc và trả lời giải. | Gửi thế khối đang luyện tập qua cùng API và xử lý kết quả trả về khi người chơi đã đổi thế khối. |
| Phát hoạt ảnh lời giải | `CubeTimeline` và `CubeSolutionScreen` đã có Tiếp, Lùi, Tự chạy, Tạm dừng, chỉnh tốc độ và đồng bộ WebView. Đã xác nhận 20/20 bước trên giả lập, kể cả khi mất mạng sau khi nhận lời giải. | Mở trình xem từ thế đang luyện tập. Nghiệm thu việc chuyển qua lại giữa hai màn, khôi phục vị trí hiển thị và dùng gợi ý một nước. |

Nguồn đối chiếu trong dự án gồm [kế hoạch Tuần 7](week-7-rubik-plan.md), [hợp đồng API](api-rubik.md) và [kết quả nghiệm thu Tuần 7](rubik-scan-solve.md).

## 1. Khối luyện tập 3×3

- Thêm lối vào **Luyện tập 3×3** tại màn **Khối lập phương**, cạnh hai luồng quét và nhập tay. Mở một thế xáo trộn từ 20 nước hợp lệ trên khối đã giải. Tránh hai nước liên tiếp cùng mặt và tạo lại nếu chuỗi đưa khối về thế đã giải. Cho phép dùng seed cố định trong test.
- Cho chọn mặt `U R F D L B` và **Xoay thuận**, **Xoay ngược**, **Xoay 180°**. **Hoàn tác** quay lại trạng thái trước nước đã xác nhận. **Về thế ban đầu** khôi phục đề đang luyện. **Xáo trộn mới** tạo đề mới. Số nước bắt đầu từ 0 sau khi xáo và chỉ đếm nước người chơi áp dụng trong lượt luyện, kể cả nước áp dụng từ gợi ý.
- Kéo nền để đổi góc nhìn. Trong chế độ luyện tập, WebView xác định mặt chạm trên sticker và chiều kéo quanh tâm mặt, rồi gửi yêu cầu xoay 90° phù hợp. Bỏ qua cử chỉ quá ngắn, không xác định được chiều hoặc đang có hoạt ảnh chưa xong. Các mặt khuất vẫn xoay được bằng nút Flutter. Giữ lời đọc hướng xoay bằng tiếng Việt, vùng chạm tối thiểu 48dp và thiết lập giảm chuyển động của Android. [Quy tắc giao diện](../DESIGN.md)
- Dùng chung asset Three.js và phần gửi, nhận lệnh hiển thị cho màn luyện tập và màn lời giải. Dart giữ thế 54 ô và lịch sử. Chỉ ghi nhận một nước khi WebView xác nhận đúng mã lệnh và trạng thái đích. Khi WebView tải lại hoặc trả sai trạng thái, đồng bộ từ nước cuối đã xác nhận và tiếp tục tại đó.

## 2. Gợi ý cho thế khối hiện tại

- **Gợi ý nước tiếp theo** gửi đúng thế 54 ô đã xác nhận qua `CubeSolveApi` và phiên đăng nhập hiện có. Hiển thị ký hiệu nước, tên mặt và chiều xoay khi nhìn thẳng vào mặt đó. **Áp dụng nước này** chạy một hoạt ảnh. **Xem lời giải** mở trình phát Tuần 7 từ cùng thế khối. Quay lại màn luyện tập giữ thế đang chơi và lịch sử.
- Lưu lời giải theo thế đã gửi. Nếu người chơi đi đúng nước đầu, dùng phần còn lại để gợi ý nước kế tiếp mà không gọi API thêm. Nếu người chơi đi khác, hoàn tác, đặt lại hoặc xáo trộn, bỏ gợi ý gắn với thế trước. Nếu API trả về sau khi thế khối đã thay đổi, bỏ phản hồi cũ. Khối đã giải hiện trạng thái hoàn thành ngay trong app.
- Khi kết nối lỗi, hết thời gian hoặc máy chủ đang bận, hiển thị thông báo và cho **Thử lại gợi ý** từ thế hiện tại. Có thể tiếp tục xoay khối cục bộ khi mất mạng. Nếu lời giải cho thế hiện tại đã được tải, dùng được gợi ý và trình xem qua tài nguyên đóng gói. Khâu giải thế mới vẫn qua API hiện có.

## 3. Kiểm thử và nghiệm thu

- **Logic và Flutter** — kiểm tra thế xáo trộn tái lập được, 20 nước hợp lệ, hoàn tác và đặt lại chính xác. Kiểm tra giữ lời giải khi đi đúng chuỗi, bỏ gợi ý khi đổi thế, bỏ phản hồi đến muộn, bỏ xác nhận WebView lặp hoặc từ phiên tải cũ, và đồng bộ lại sau lỗi hiển thị. Quét camera và nhập tay vẫn mở được lời giải bằng đường đi hiện có.
- **Máy chủ** — chạy lại build và test Node.js cùng bộ tích hợp JWT/MySQL. Đối chiếu lời giải của một thế do Flutter xáo trộn bằng cách áp dụng chuỗi với `CubeState` rồi kiểm tra chuỗi 54 ô đã giải. Kiểm tra trạng thái bất khả thi, giới hạn yêu cầu và `/health` khi có nhiều yêu cầu giải. Thử cho một job thực sự quá thời gian rồi xác nhận yêu cầu kế tiếp giải được sau khi worker khởi động lại. Test Tuần 7 đã kiểm tra phản hồi `504` bằng lỗi giả lập.
- **Android** — build APK và kiểm thử trên giả lập. Từ Trang chủ tạo đề, kéo và dùng nút để xoay, xin gợi ý, áp dụng đúng một nước rồi xem đủ lời giải đến trạng thái đã giải. Kiểm tra Tạm dừng, Tiếp, Lùi, đổi tốc độ, tải lại WebView và mất mạng trước, sau khi nhận lời giải. Thử xoay màn hình, xuống nền rồi quay lại, đọc bằng TalkBack và thiết lập giảm chuyển động. Đối chiếu trên điện thoại Android thật khi có thiết bị, ghi riêng kết quả của giả lập và điện thoại.
- **Bàn giao** — khi bắt đầu triển khai, tạo nhánh `codex/week-8-rubik-hints` từ `71bd03b` và commit kế hoạch trước mã. Sau khi nghiệm thu, cập nhật tài liệu hướng dẫn, merge vào `develop` và tạo tag `week-8`.

## Giả định về phạm vi

Luyện tập là phiên chơi cục bộ sau khi vào Trang chủ. Gợi ý Tuần 8 là bước tiếp theo của chuỗi giải Kociemba, dùng chung bộ giải đang có. Phần học giải theo từng tầng là một chế độ riêng trong tương lai.
