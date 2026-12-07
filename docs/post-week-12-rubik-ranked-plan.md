# Kế hoạch con · Rubik 3×3 Xếp hạng

> Đã duyệt mẫu 1 cho màn chơi, mẫu 2 cho kết quả và bố cục hiện có cho Bảng xếp hạng.

**Mục tiêu** — Hoàn thành phần tính điểm Rubik và xếp hạng theo trò ở mục 7.6 và 7.7 của master plan. Người chơi tự giải ván Rubik 3×3 do máy chủ tạo, nhận điểm, rồi xem kết quả đã lưu trong Hồ sơ và Bảng xếp hạng.

**Mốc đối chiếu** — Nhánh `develop` tại `ea33ad4`, trùng với `origin/develop` ngày 05/12/2026.

## Đối chiếu với master plan

| Nhóm | Trạng thái trên develop |
| --- | --- |
| Tuần 1–4 | Có khung Flutter, REST/MySQL, đăng ký, đăng nhập và khôi phục phiên. Sudoku có ba độ khó, đồng hồ, ghi chú, đếm lỗi, xác thực nước đi và chấm điểm trên máy chủ. |
| Tuần 5–6 | Xếp hình 3×3/4×4 và Caro với máy có chế độ Luyện tập và Xếp hạng. Hồ sơ có lịch sử và Bảng xếp hạng lọc theo trò, độ khó và thời kỳ cho Sudoku, Xếp hình, Caro. |
| Tuần 7–8 | Có Rubik 3×3 WebView, xoay lớp, đổi góc nhìn, xáo trộn, gợi ý từng nước, phát lời giải và quét/nhập màu. **Thiếu ván Rubik chấm điểm trên server và bộ lọc Rubik trong Xếp hạng, Hồ sơ.** Route Rubik hiện phục vụ `/solve`. `ScoreGame` phía Flutter và server gồm ba trò có điểm hiện tại. Xem [API Rubik](api-rubik.md). |
| Tuần 9–10 | Có thách đấu Sudoku cùng đề, kết quả/ELO, bảng ELO, chat 1–1, online và tin chưa đọc. |
| Tuần 11 và các mục A–F | Cả sáu mục đã có phần triển khai, gồm AI Coach Sudoku, quét Rubik, Sudoku OCR, Sudoku thích ứng, replay và phân tích Caro, cùng nhiệm vụ hằng ngày, chuỗi chơi và huy hiệu. Coach đã kiểm tra với nhà cung cấp mô phỏng và luồng dự phòng. Cấu hình máy chủ local hiện thiếu khóa Coach nên còn ca gọi GroqCloud thật. Xem [nghiệm thu AI Coach](post-week-12-sudoku-adaptive-plan.md). |
| Tuần 12 và bàn giao | Báo cáo, slide, Postman có trong repo. APK và video demo tồn tại trong gói local. APK ghi mốc nguồn `44765dd`, trước các tính năng bổ sung. Tài liệu nghiệm thu còn chờ Android thật, hướng dẫn demo liệt kê migration đến 006 trong khi develop đã có 008. GitHub hiện có tag tuần 1–11 và nhánh `main` ở mốc Tuần 1. Xem [plan Tuần 12](week-12-submission-plan.md) và [kết quả QA](submission/qa-results.md). |

**Thứ tự đề xuất** — Làm điểm Rubik và đưa vào bảng xếp hạng trước vì hai mục liên quan tiêu chí tính điểm và xếp hạng trong master plan. Sau đó cập nhật bộ bàn giao, chạy ca Android thật và GroqCloud khi có thiết bị và khóa, rồi chốt mốc phát hành. Chọn ảnh cho Xếp hình và danh sách bạn bè là các hạng mục tùy chọn có thể xếp sau.

## Phạm vi và luật đề xuất

- Trong mục Rubik thêm **Xếp hạng 3×3**. Dùng khối WebView hiện có để chơi bằng cử chỉ hoặc nút xoay. Luồng Luyện tập, Quét bằng camera và Nhập màu tiếp tục phục vụ học cách giải. Một kết quả xếp hạng chỉ xuất phát từ phiên do server mở cho người chơi đó.
- Mỗi ván dùng thế xáo trộn 20 lượt xoay do server sinh, tránh hai nước cùng mặt liên tiếp và loại thế đã giải. Mở ván sau khi WebView sẵn sàng. Máy chủ bắt đầu đồng hồ khi tạo phiên, chốt khi chấp nhận nước cuối. Thời gian tiếp tục trôi khi ứng dụng xuống nền hoặc mất mạng. Một lượt ký hiệu như `R`, `R'` hoặc `R2` đều tính một nước.
- Điểm đề xuất là `max(0, 1000 - thời_gian_giây - 5 × số_nước - 40 × số_gợi_ý)`. Ví dụ 145 giây, 54 nước, 1 gợi ý cho 545 điểm. Một gợi ý được ghi nhận khi server cấp một nước hợp lệ cho trạng thái hiện tại. Mở lại gợi ý ở cùng phiên bản bàn trả cùng kết quả và chỉ tính một lần. Điểm, thời gian, số nước và số gợi ý đều lấy từ máy chủ.
- Bảng Rubik dùng một hạng mục **3×3**, lọc theo **Tuần / Tháng / Toàn thời gian**. Sắp theo điểm giảm dần. Nếu bằng điểm, ưu tiên thời gian thấp hơn. Hồ sơ có dòng kết quả với điểm, thời gian và số nước. ELO thách đấu Sudoku, chuỗi chơi và danh sách nhiệm vụ ngày tiếp tục dùng các điều kiện nghiệp vụ hiện tại.

## Các bước triển khai sau khi chọn UI

- [x] **1. Kiểm chứng xoay khối và tính điểm server.** Thêm `server/src/rubik/ranked-rules.ts` và `server/test/rubik-ranked.test.mjs`. Dùng phép `applyMoves`/`cubeFromMoves` từ thư viện đã cài `@turnwise/cube-solver` và chuẩn hóa ký hiệu theo hợp đồng hiện tại. Kiểm tra 18 ký hiệu, nước nghịch đảo, xáo trộn hợp lệ và kết quả biên của công thức điểm. Tạo fixture các chuỗi xoay đối chiếu trạng thái `URFDLB` với `app/lib/games/rubik/cube.dart`.
- [x] **2. Lưu phiên và kết quả.** Thêm migration `server/sql/009_rubik_ranked.sql` và `server/src/rubik/ranked-store.ts`. Tận dụng game `rubik` đã seed và `game_sessions`/`scores`. Bảng bổ sung lưu trạng thái khối, số thứ tự nước, nước cuối và phiếu gợi ý gần nhất. Dùng `medium` làm giá trị độ khó nội bộ cố định cho 3×3. Mỗi lần đổi trạng thái phải xác thực chủ phiên và khóa dòng trong giao dịch. Khi chính nước cuối đưa khối về trạng thái đã giải, ghi mốc hoàn tất và đúng một hàng điểm trong cùng giao dịch. Thử gửi trùng nước cuối, đồng thời từ hai thiết bị, mở ván rồi bỏ giữa chừng và chạy migration trên schema đã có dữ liệu đến 008.
- [x] **3. API cho ván.** Gắn các route có JWT dưới `/api/games/rubik/ranked` trong `server/src/app.ts`. Các route gồm `POST /new`, `GET /:sessionId`, `POST /:sessionId/move` với `{moveNo, move}` và `POST /:sessionId/hint` với `{moveNo}` hiện tại. Phản hồi chung gồm `sessionId, facelets, moveNo, hintsUsed, startedAt, serverNow, result`; `result` chứa `score, durationSec, moveCount, hintsUsed` khi đã lưu. Phản hồi gợi ý thêm `hintMove` và số thứ tự nước mà gợi ý áp dụng. Nước trùng cùng nội dung trả trạng thái hiện có, nước sai thứ tự báo xung đột để Flutter đồng bộ lại. Gợi ý chạy worker solver hiện có ngoài giao dịch, rồi kiểm tra bàn còn đúng phiên bản trước khi ghi. Thử lỗi mạng khi server đã nhận nước, gợi ý chạy đồng thời với nước mới, quyền truy cập chéo tài khoản và giới hạn tốc độ gọi.
- [x] **4. Flutter và bảng điểm.** Thêm `cube_ranked_api.dart` và `cube_ranked_screen.dart` cạnh `cube_practice_screen.dart`, tích hợp ở `cube_entry_screen.dart` và `app/lib/core/api_client.dart`. Tận dụng WebView và bộ điều khiển render. Hiện đồng hồ, số nước, gợi ý và phí điểm. Cho phép một nước chờ xác nhận và đồng bộ lại khối từ API khi kết nối trở lại. Phân biệt thao tác đang gửi với nước đã được máy chủ ghi nhận. Hiện kết quả theo dữ liệu server. Mở rộng `ScoreGame`, `server/src/scores/query.ts`, `leaderboard_pane.dart` và `profile_pane.dart` cho Rubik. Kiểm tra bộ lọc 3×3, hạng của mình ngoài trang đầu, người chưa có kết quả và dữ liệu ba trò cũ vẫn đọc đúng.
- [x] **5. Nghiệm thu.** Chạy build và test Node.js, tích hợp MySQL thử nghiệm, `dart analyze` và `flutter test`. Trên Android giải ván xếp hạng theo bộ nước thử xác định, thử lại sau mất kết nối và kiểm tra tài khoản khác. Đối chiếu màn kết quả, bảng xếp hạng và bản ghi cùng phiên trong MySQL, gồm số nước, thời gian, số gợi ý và điểm. Chạy lại một ca Luyện tập, Quét Rubik và xin lời giải để bắt lỗi hồi quy. Cập nhật tài liệu API và Postman theo API thực tế sau triển khai.

## Mẫu giao diện để chọn

| Mẫu | Cách áp dụng cho Neuro Play | Ảnh và nguồn |
| --- | --- | --- |
| **1 · Magic Cube Puzzle 3D** | Ưu tiên diện tích thao tác cho khối 3D, giữ đồng hồ và số nước ở một vùng nhỏ sát khối. Các nút xoay nằm dưới khối theo kiểu điều khiển hiện có của Neuro Play. | [Ảnh màn chơi](https://cdn.aptoide.com/imgs/8/f/3/8f3cba2a88a794a51257d65f439a646c_screen.png) · [Ứng dụng trên Google Play](https://play.google.com/store/apps/details?id=com.maximko.cuber) |
| **2 · CubeTimer** | Dùng thứ bậc của thẻ chi tiết kết quả. Điểm là số lớn nhất ở màn **Hoàn thành**, bên dưới là thời gian, số nước và số gợi ý. | [Ảnh thẻ chi tiết](https://f-droid.org/repo/com.danilolutz.cubetimer/en-US/phoneScreenshots/4.png) · [Trang CubeTimer trên F-Droid](https://f-droid.org/packages/com.danilolutz.cubetimer/) |
| **3 · CuberPal Weekly Comp** | Tham khảo cách làm nổi bật thứ hạng trên màn bảng điểm. Áp dụng cho hạng của mình và có thể dùng bục nhỏ cho top 3 trước danh sách, tùy mẫu được chọn. | [Ảnh bảng thành tích](https://www.cuberpal.com/product-media/weekly-comp-arena-leaderboard.webp) · [Trang giới thiệu CuberPal](https://www.cuberpal.com/#screenshots) |

Các màn dùng nhãn tiếng Việt và token trong [DESIGN.md](../DESIGN.md), [STYLE.md](../STYLE.md). Tab Rubik dùng bộ lọc và hàng xếp hạng hiện có.

## Kết quả nghiệm thu

- APK QA x64 cài trên giả lập Android. Chơi toàn bộ chuỗi giải ngược qua các nút xoay trên màn hình, dùng gợi ý từ solver đang chạy. Ván `1763` dùng 20 nước, 1 gợi ý và 59 giây, lưu 801 điểm. Ca này thử ngắt kết nối và dùng nút đồng bộ sau khi nối lại. Màn Bảng xếp hạng và Hồ sơ trên Android cùng hiển thị 801 điểm.
- Bản APK cuối mở ván `1847` và hiển thị khối ngay sau khi tạo phiên. Kết quả trên màn hình và MySQL thử nghiệm cùng ghi 822 điểm, 38 giây, 20 nước và 1 gợi ý. API phiên, API lịch sử và API xếp hạng trả cùng kết quả.
- Mở Luyện tập, xin gợi ý và mở màn Lời giải 3D trên giả lập. Luồng Quét mở đến màn hướng dẫn cấp quyền camera. Không dùng ảnh Rubik vật lý trong lượt thử này.
- `dart analyze` sạch. 103 kiểm thử Flutter, 40 kiểm thử Node.js và 28 kiểm thử tích hợp MySQL đạt. Migration 009 đã chạy trên schema thử nghiệm.
