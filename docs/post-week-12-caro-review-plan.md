# Kế hoạch con · Xem lại và phân tích ván Caro

> Đã duyệt mẫu 2 cho bàn cờ và điều hướng, mẫu 1 cho thẻ phân tích. Triển khai và kiểm tra theo từng hạng mục.

**Mục tiêu** — Xem lại ván Caro với máy từ màn Kết quả hoặc Hồ sơ. Nhảy tới một nước của người chơi, xem lý do và thử nhìn nước thay thế trên bàn cờ.

**Căn cứ** — Master plan mục 7.4 yêu cầu lưu nước đi để replay. Mục 8, ý tưởng E, yêu cầu dùng lịch sử nước đi và minimax để phân tích ván. Dùng luật hiện có của Neuro Play, bàn 15×15 và thắng khi có ít nhất năm quân liên tiếp. [Plan Tuần 5](week-5-puzzle-caro-plan.md) · [DESIGN.md](../DESIGN.md) · [STYLE.md](../STYLE.md)

**Hiện trạng** — `CaroReplay` đã có bàn chỉ xem, đánh dấu nước vừa đi và nút Tiến/Lùi. Ván Xếp hạng có thể mở replay từ Kết quả nhờ danh sách nước giữ trong bộ nhớ, còn MySQL chỉ giữ bàn hiện tại, số lượt và lượt gần nhất. Vì vậy Hồ sơ chưa thể dựng lại thứ tự các ván đã lưu trước đây.

## Phạm vi và luồng sử dụng

- **Ván Xếp hạng mới** xem được từ **Kết quả → Xem lại ván** và **Hồ sơ → Lịch sử điểm → Cờ Caro → Xem lại ván**. Màn replay có số nước, dấu X/O, tọa độ, nút **Về đầu / Lùi / Tiến / Về cuối** và danh sách nhận xét sau khi người chơi chọn **Phân tích ván**.
- **Ván Luyện tập** dùng màn replay và bộ phân tích ngay từ Kết quả với lịch sử cục bộ của ván. Lịch sử trong Hồ sơ tiếp tục dựa trên ván Xếp hạng đã lưu. Ván cũ thiếu thứ tự vẫn hiện điểm, kết quả và trạng thái **Chưa có dữ liệu xem lại**.
- Khi chọn nhận xét ở nước `n`, dựng bàn ở ngay trước nước đó. Đánh dấu bằng hai hình khác nhau cho **Bạn đã đánh** và **Nước đề xuất**, kèm tọa độ. Nút **Xem nước đề xuất** chỉ hiển thị bản minh họa, để người chơi quay về diễn biến thật ngay tại nước đang xem.
- Giao diện phân tích đặt cạnh hoặc dưới bàn tùy chiều rộng. Giữ vùng chạm điều hướng tối thiểu 48 dp, hỗ trợ bàn phóng to đang có và đọc nước bằng TalkBack. Luồng phân tích dùng minimax cục bộ, hoạt động sau khi tải replay và không tiêu điểm thưởng Sudoku.

## Mẫu UI để duyệt

| Mẫu | Bố cục tham khảo | Áp dụng cho Neuro Play |
| --- | --- | --- |
| **1 · Chess.com Game Review** | Bàn cờ đi cùng thẻ giải thích nước đang xem và thao tác xem nước thay thế | Khi bấm **Phân tích ván**, hiện danh sách tối đa ba nhận xét. Chọn một nhận xét để nhảy tới đúng nước và đọc giải thích ngay dưới bàn. [Bài giới thiệu có ảnh](https://www.chess.com/news/view/chesscom-releases-new-mobile-game-review#h-game-review-hits-mobile) |
| **2 · Gomoku của Masanao Baba** | Bàn 15×15 chiếm phần chính, hàng nút ngắn ngay bên dưới | Ưu tiên kích thước bàn trên Android. Giữ bốn nút điều hướng sát bàn, mở nhận xét ở bảng phía dưới khi cần. [Ảnh giao diện](https://image.yoyaku-top10.jp/uploads/capture/image/1198/65/6c857e07-56be-402c-9033-dd9e534cc580.jpg) · [Trang giới thiệu](https://yoyaku-top10.jp/apps/MjM3NTM?os=ios) |

Dùng chữ X/O, màu và thành phần giao diện của Neuro Play.

## Quy tắc phân tích

| Nhãn | Điều kiện có thể kiểm tra | Cách giải thích |
| --- | --- | --- |
| Bỏ lỡ nước thắng ngay | Trước lượt X có ít nhất một ô tạo chuỗi thắng, nhưng nước X đã đánh không kết thúc ván thắng | Nêu tọa độ có thể nối đủ năm quân |
| Bỏ lỡ nước chặn | Sau nước X đã đánh, O có nước thắng ngay. Trước đó có ít nhất một nước X hợp lệ làm O hết toàn bộ nước thắng ngay | Nêu ô gây nguy hiểm và tọa độ chặn |

- Xét nước thắng ngay trước. Khi có nhiều phương án đạt cùng điều kiện, dùng minimax hiện tại xếp hạng **chỉ trong các ô đã kiểm chứng**. Tái sử dụng tìm kiếm đang mặc định cho O bằng cách đổi góc nhìn hoặc nhận tham số bên cần xét, giữ hành vi AI đang chơi. Nếu hết ngân sách, lấy ô đầu tiên theo thứ tự tọa độ trong nhóm đã kiểm chứng.
- Mỗi lượt X có tối đa một nhận xét. Hiển thị tối đa ba nhận xét, ưu tiên bỏ lỡ thắng rồi bỏ lỡ chặn. Trong từng nhóm, dùng thứ tự của ván. Trường hợp đối thủ có nhiều đường thắng và không có nước chặn hết thì dùng trạng thái trung tính, hoặc **Không phát hiện lỗi chiến thuật rõ ràng** khi cả ván không có nhận xét.
- Chạy phân tích theo yêu cầu trong một isolate, theo ngân sách tìm kiếm hiện tại và tối đa ba lần xếp hạng. Màn vẫn cho lùi/tiến khi đang phân tích. Bỏ kết quả đến muộn nếu màn replay đã đóng hoặc ván đã đổi.

## Các hạng mục triển khai

### 1. Ghi từng lượt Caro trong MySQL

- [x] Thêm `server/sql/008_caro_turns.sql`. Bảng `caro_turns` có `(session_id, move_no)` làm khóa chính, `player_cell` bắt buộc, `computer_cell` có thể `NULL`, khóa ngoại tới phiên. Ô ở khoảng `0–224`. `move_no` trong bảng là lượt của người chơi. Một lượt có một nước X và tối đa một nước O.
- [x] Ghi lượt trong `server/src/ranked/store.ts` sau khi kiểm tra số lượt dưới khóa và trong cùng giao dịch với cập nhật bàn. Yêu cầu gửi lại đúng lượt trả biên nhận hiện tại. Một lượt mới hoặc cập nhật bàn lỗi phải rollback cùng nhau. Chỉ thực hiện ghi này cho Caro.
- [x] Bổ sung migration và kiểm thử `server/integration/auth.mjs` cho hai yêu cầu cùng lượt, nước máy rỗng khi X thắng hoặc lấp ô cuối, ván O thắng, và thử lại sau khi chốt điểm. Kiểm tra chuỗi đã ghi dựng đúng bàn cuối. Ván đang chơi trước migration có thể hoàn tất và lưu điểm, đồng thời chỉ được đánh dấu xem lại khi lịch sử bắt đầu từ lượt 1 và đầy đủ.

### 2. API replay và mục lịch sử Caro

- [x] Thêm `GET /api/games/caro/sessions/:sessionId/replay` trong `server/src/ranked/router.ts` với JWT và `Cache-Control: no-store`. Dùng `loadProgress` và dữ liệu đã chốt trong MySQL. API trả `{ sessionId, difficulty, outcome, score, durationSec, finishedAt, moves }`. `moves` xếp theo từng quân thực tế dưới dạng `{ cellIndex, mark }`, `mark` là `x` hoặc `o`.
- [x] Trả `404` nếu ván không tồn tại, thuộc tài khoản khác hoặc lịch sử không đủ. Ván của chủ đang chơi trả `409`. Khi đọc chuỗi, kiểm tra số lượt liền nhau, ô hợp lệ, lượt không bị trùng ô và bàn cuối khớp. Dựng đường thắng từ nước cuối bằng luật hiện tại.
- [x] Thêm `replayAvailable` cho các mục Caro trong `server/src/scores/query.ts` và `app/lib/scores/competition_api.dart`. Kiểm tra có đủ lượt theo khóa chính, từ `1` tới `ranked_game_progress.move_no`, trong truy vấn trang hiện tại. Flutter chỉ hiện nút cho mục có cờ này. API điểm số, kết quả ván và bảng xếp hạng tiếp tục dùng cấu trúc hiện có.

### 3. Phân tích và giao diện Flutter

- [x] Thêm `app/lib/games/caro/caro_analysis.dart`. Mỗi nhận xét gồm `{ ply, reason, playedCell, suggestedCell }`, `ply` là số thứ tự của quân thật tính từ 1. Dùng `CaroBoard` để kiểm chứng nước thắng, nước chặn và tạo bàn tại `ply - 1`. Kiểm thử riêng bỏ lỡ thắng, bỏ lỡ chặn, hai đường thắng không thể chặn, nước thắng thay cho chặn, giới hạn ba nhận xét và đường chéo sát biên.
- [x] Tái sử dụng `CaroReplay` cho ván local và ván mở qua `app/lib/core/api_client.dart`. Nối **Xem lại ván** từ `profile_pane.dart`, có trạng thái tải, thử lại, hết phiên và thiếu dữ liệu. Đảm bảo xem nước đề xuất không ghi điểm, sửa bàn hay thay đổi lịch sử.
- [x] Kiểm thử widget cho chuyển bước đầu/cuối, nhảy đến nhận xét, phân biệt nước thật và đề xuất, tắt lớp đề xuất khi đổi bước, tài khoản khác và đóng màn khi isolate đang chạy. Chạy `npm.cmd run build`, `npm.cmd test`, `npm.cmd run test:auth`, `dart analyze` và `flutter test`.

### 4. Nghiệm thu trên Android

- [x] Chơi hết một ván Xếp hạng, xem ngay từ Kết quả, đóng và mở lại app rồi xem từ Hồ sơ. So thứ tự ô X/O, tổng số nước và kết quả với `caro_turns`, `ranked_game_progress` và `scores` trong MySQL.
- [x] Dùng ván kiểm thử có nước bỏ lỡ thắng và nước bỏ lỡ chặn, bấm từng nhận xét và so tọa độ với bàn. Kiểm tra thêm ván cũ, ván hòa, ván kết thúc bằng nước X và màn hẹp bằng kiểm thử tự động.

Khi đưa tính năng sang MySQL chính, nạp migration 008 trước khi khởi động API mới.

## Kết quả nghiệm thu

- Giả lập Android API 36 đã hoàn tất ván Caro Xếp hạng, mở replay từ Kết quả, đóng app rồi mở lại ván từ Hồ sơ. Từng bước trên màn hình khớp API và MySQL thử nghiệm. MySQL ghi 5 lượt, tổng 10 nước X/O. Dựng bàn từ `caro_turns` cho ra đúng bàn cuối trong `ranked_game_progress` và kết quả Thua đã lưu.
- Trên cùng giả lập, ván kiểm thử 12 nước hiện đúng **Bỏ lỡ nước thắng ngay** ở nước 9, đề xuất hàng 5 cột 5. Nhận xét **Bỏ lỡ nước chặn** ở nước 11 đề xuất hàng 11 cột 5. Bản minh họa chỉ thay đổi bàn đang xem.
- Kiểm thử tích hợp bao gồm ván X thắng, O thắng, hòa hết bàn, gửi lại lượt đã chốt, lịch sử thiếu do tạo trước migration và truy cập ván bằng tài khoản khác. Kiểm thử Flutter bao gồm bản minh họa nước thay thế, phóng to, đóng replay khi đang phân tích và thử lại tải ván khi lỗi mạng.
- `dart analyze` sạch. Build APK debug thành công. Đã qua 99 kiểm thử Flutter, 34 kiểm thử Node.js và 26 kiểm thử tích hợp API/MySQL.
