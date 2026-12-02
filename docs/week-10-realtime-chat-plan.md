# Neuro Play · Kế hoạch Tuần 10

## Mục tiêu và mốc bắt đầu

Triển khai **chat văn bản 1–1** theo mục 5, 6, 7.9 và 9 của master plan. Hai tài khoản Android gửi và nhận tin qua Socket.IO, xem lịch sử từ MySQL, thấy trạng thái online và số tin chưa đọc. Mốc bắt đầu là `develop` và tag `week-9` tại `e83bb57`.

| Hạng mục | Đã có ở Tuần 9 | Việc Tuần 10 |
| --- | --- | --- |
| Phiên và kết nối | Express và Socket.IO dùng chung HTTP server. Namespace `/matches` xác thực JWT và phiên MySQL. Flutter có `AuthController.requestWithSession`. | Thêm `/chat` trên cùng Socket.IO server. Dùng lại kiểm tra phiên, làm mới token và quy trình nối lại. |
| Điều hướng | Trang chủ, Xếp hạng, Hồ sơ và mục Thách đấu bên trong Sudoku. | Thêm nút **Tin nhắn** trên thanh Trang chủ, kèm tổng số tin chưa đọc. |
| Dữ liệu | MySQL đang ở migration `005_realtime_matches.sql`. | Thêm migration `006_direct_chat.sql` cho cuộc trò chuyện, tin nhắn và mốc đọc của mỗi người. |

## Mẫu giao diện đã chốt

Sau khi lập kế hoạch, trình từ một đến ba mẫu giao diện có sẵn trên mạng. Chốt mẫu hoặc các phần cần kết hợp cùng người dùng trước khi bắt đầu triển khai. Tuần 10 có ba lựa chọn.

Người dùng chọn bố cục Socialite cho hai màn riêng và cách bố trí giờ gửi, số chưa đọc bên phải của SimpleX Chat. Giao diện dùng màu, kiểu chữ và thành phần của Neuro Play.

- **1. Socialite** — bố cục Android gọn với hộp thư và màn trò chuyện riêng. [Ảnh hai màn](https://developer.android.com/static/codelabs/codelab-adaptive-apps/img/e9e4541f0f76d669_2880.png) · [Android Developers](https://developer.android.com/codelabs/codelab-adaptive-apps#2)
- **2. FluffyChat** — bong bóng bo tròn, tin gửi có nền màu riêng và ô nhập nổi ở cuối. Tham khảo hai khung trong ảnh cho hai màn lần lượt trên điện thoại. [Ảnh hộp thư và cuộc trò chuyện](https://matrix.org/blog/img/2020-01-24-fluffy.png) · [Matrix.org](https://matrix.org/blog/2020/01/24/this-week-in-matrix-2020-01-24/)
- **3. SimpleX Chat** — danh sách gọn với giờ gửi và số chưa đọc cùng nằm bên phải. Phù hợp để tham khảo riêng hộp thư. [Ảnh hộp thư](https://simplex.chat/blog/images/20230722-filter.png) · [SimpleX Chat](https://simplex.chat/blog/20230722-simplex-chat-v5-2-message-delivery-receipts.html#filter-favorite-and-unread-chats)

## 1. Hộp thư và màn trò chuyện Flutter

- **Tin nhắn** mở danh sách cuộc trò chuyện, sắp xếp theo tin mới nhất. Mỗi dòng hiển thị tên đối phương, tin gần nhất, thời gian, số chưa đọc và nhãn **Đang online** khi có kết nối hợp lệ. **Tin nhắn mới** mở hoặc tạo cuộc trò chuyện từ tên tài khoản chính xác. Dòng mới xuất hiện trong hộp thư sau tin nhắn đầu tiên.
- Màn trò chuyện hiển thị bong bóng tin gửi và tin nhận theo thứ tự, giờ gửi và ô nhập văn bản. Tải 30 tin mới nhất khi mở và tải trang cũ hơn khi cuộn lên. Giữ vị trí đọc khi nạp lịch sử. Khi đang đọc tin cũ, có nút **Tin mới** để về cuối cuộc trò chuyện.
- Tin vừa gửi hiện **Đang gửi**, sau đó dùng nội dung và thời gian đã được máy chủ xác nhận. Nếu mất phản hồi, nút **Thử lại** gửi lại cùng mã yêu cầu. Giữ tin đang gửi trong phiên app hiện tại. Khi app mở lại, tải lịch sử đã lưu từ máy chủ.
- Chỉ cập nhật đã đọc khi người nhận mở đúng cuộc trò chuyện và app ở tiền cảnh. Ghi mốc **đã đọc đến** tin mới nhất đã hiển thị trong vùng đọc, tính cả các tin trước mốc. Mở hộp thư hoặc thấy thông báo ở Trang chủ giữ nguyên số chưa đọc. Đồng bộ số chưa đọc giữa các thiết bị của cùng tài khoản. Nhãn online, số chưa đọc và trạng thái gửi có nội dung đọc được bằng TalkBack. [Quy tắc giao diện](../DESIGN.md)

## 2. MySQL và quy tắc tin nhắn

- `chat_conversations` lưu cặp ID người dùng theo thứ tự cố định với khóa duy nhất cho cặp. `chat_members` lưu mốc `last_read_seq` của mỗi thành viên. `chat_messages` lưu người gửi, người nhận, `seq`, nội dung văn bản và thời gian máy chủ. Tạo bảng và chỉ mục để chạy migration trên schema đã có dữ liệu Tuần 9, đồng thời kiểm tra chạy lại giữ nguyên dữ liệu.
- Trong một giao dịch, khóa cuộc trò chuyện, xác nhận hai thành viên, kiểm tra mã gửi lại, cấp `seq` tiếp theo, ghi tin và cập nhật tin mới nhất. Khóa duy nhất `(conversation_id, sender_id, client_message_id)` bảo đảm gửi lại đúng nội dung trả về bản ghi đã lưu. Cùng mã với nội dung khác trả lỗi xung đột. Dùng khóa `(conversation_id, seq)` cho phân trang và thứ tự tin.
- Số chưa đọc của một người là số tin gửi đến họ có `seq` lớn hơn `last_read_seq`. Máy chủ kiểm tra mốc cần đánh dấu thuộc đúng cuộc trò chuyện rồi chỉ tăng mốc đọc. Tin đến sau mốc đó vẫn được tính chưa đọc. Dùng chỉ mục theo người nhận, cuộc trò chuyện và `seq` để tính số chưa đọc.
- Xác định người gửi từ phiên đăng nhập và người nhận từ cuộc trò chuyện. API chỉ trả thông tin công khai cần để hiển thị đối phương. Chấp nhận văn bản từ 1 đến 1.000 mã Unicode sau khi bỏ khoảng trắng ở hai đầu, giữ xuống dòng và emoji. Giới hạn nhịp mở cuộc trò chuyện và gửi tin theo tài khoản.

## 3. API, Socket.IO và nối lại

- `POST /api/chat/conversations` mở hoặc tạo cuộc trò chuyện theo tên tài khoản. `GET /api/chat/conversations` trả danh sách có phân trang và tổng số tin chưa đọc của tài khoản. `GET /api/chat/conversations/:id/messages` tải lịch sử với con trỏ `before` hoặc lấy phần còn thiếu với `after`. `POST /api/chat/conversations/:id/read` cập nhật mốc đã đọc. Mỗi endpoint yêu cầu phiên hợp lệ và kiểm tra quyền thành viên với cuộc trò chuyện được yêu cầu.
- Flutter gửi `chat:send` kèm `conversationId`, `clientMessageId` và `content`. Server chỉ xác nhận gửi và phát `chat:receive` sau khi commit MySQL. Cả người gửi và người nhận có thể đồng bộ tin trên thiết bị khác qua phòng riêng của tài khoản. Sự kiện `chat:inbox` yêu cầu làm mới hộp thư và số chưa đọc sau khi có tin hoặc mốc đọc mới. [Socket.IO Rooms](https://socket.io/docs/v4/rooms/)
- Xác thực access token qua `auth` khi mở socket và kiểm tra phiên còn hiệu lực ở các thao tác gửi, nhận. Khi token hết hạn hoặc phiên bị thu hồi, đóng kết nối chat tương ứng. Flutter dùng luồng làm mới phiên để nối lại. Trạng thái online là có ít nhất một kết nối chat hợp lệ ở tiền cảnh. Phát `chat:presence` cho những người đã có lịch sử trò chuyện với tài khoản đó. [Socket.IO Middleware](https://socket.io/docs/v4/middlewares/)
- Khi kết nối lại, tải hộp thư và các trang tin sau `seq` cuối đã đồng bộ của cuộc trò chuyện đang mở. Nếu sự kiện mới tạo khoảng trống trong dãy tin, tải phần thiếu trước khi tăng mốc đồng bộ. Gộp lịch sử, sự kiện và xác nhận theo `(conversationId, seq)`. Không hiển thị trùng khi xác nhận và sự kiện đến sát nhau hoặc khi người gửi thử lại. [Socket.IO Delivery Guarantees](https://socket.io/docs/v4/delivery-guarantees/)

## 4. Kiểm thử và bàn giao

- **Node.js và MySQL** — nâng từ schema Tuần 9. Kiểm tra hai yêu cầu mở cùng cặp chỉ tạo một cuộc trò chuyện, gửi đồng thời vẫn đúng thứ tự, gửi lại sau khi mất xác nhận chỉ tạo một dòng, phân trang không bỏ tin và mốc đọc luôn tăng. Xác minh tài khoản thứ ba và phiên hết hạn hoặc bị thu hồi bị từ chối qua HTTP và Socket.IO. Kiểm tra chuỗi tiếng Việt có dấu, emoji và tin vượt giới hạn.
- **Flutter** — phân tích tĩnh, chạy kiểm thử và build APK. Kiểm tra badge ở Trang chủ, đánh dấu đã đọc theo màn đang mở, giao diện ở cỡ chữ lớn, trạng thái Đang gửi và Thử lại. Đăng xuất rồi đăng nhập tài khoản khác để xác minh dữ liệu trong giao diện thuộc đúng phiên.
- **Hai máy Android** — dùng hai giả lập hoặc một giả lập và một điện thoại. Gửi hai chiều, đối chiếu nội dung và thứ tự với MySQL. Thử đóng app người nhận, gửi thêm tin, mở lại rồi kiểm tra online, lịch sử và số chưa đọc trước và sau khi mở cuộc trò chuyện. Ngắt mạng lúc gửi rồi thử lại để xác minh tin chỉ hiện một lần. Mở hai thiết bị cùng tài khoản để kiểm tra mốc đọc và trạng thái online.
- **Hồi quy và Git** — xác nhận thách đấu Sudoku vẫn nhận thông báo và giữ kết quả khi chat đang kết nối. Khi bắt đầu triển khai, tạo `codex/week-10-realtime-chat` từ `e83bb57` và commit kế hoạch trước mã. Ghi kết quả kiểm thử hai máy và MySQL trước khi merge vào `develop` và tạo tag `week-10`.

## Giả định về phạm vi

Bản đầu dùng tin nhắn văn bản 1–1, bắt đầu cuộc trò chuyện bằng tên tài khoản và chạy trên một tiến trình Node.js. Badge và thông báo cập nhật khi app kết nối. Phạm vi nghiệm thu tập trung vào gửi nhận hai chiều, lịch sử tin nhắn, trạng thái online và số chưa đọc.

## Kết quả nghiệm thu

- Build APK debug và chạy trên hai giả lập độc lập Android 16 (API 36). Mở cuộc trò chuyện theo tên tài khoản, gửi và nhận hai chiều, xem giờ gửi và badge chưa đọc ở mép phải hộp thư. Tin đầu tiên làm badge tăng lên 1 ở Trang chủ và hộp thư, rồi về 0 khi người nhận mở màn chat.
- Đóng app người nhận để xác minh nhãn **Ngoại tuyến** trên máy gửi. Gửi thêm hai tin, mở lại app người nhận và kiểm tra nhãn online cùng badge 2. Badge giữ nguyên khi chỉ vào hộp thư và về 0 sau khi mở cuộc trò chuyện.
- Đối chiếu cuộc trò chuyện thử nghiệm `1` trong MySQL. Bốn tin `seq` 1–4 khớp nội dung, người gửi, thời gian và thứ tự. Mốc đọc của hai tài khoản đều là 4 sau luồng trên. Nạp lại migration `006` giữ nguyên lịch sử.
- Kiểm thử lại thách đấu Sudoku khi chat đang kết nối. Hai máy nhận lời mời, bắt đầu trận và hiển thị ELO 1016 và 984 sau khi một người bỏ cuộc. Buổi nghiệm thu sử dụng một tiến trình Node.js trên cùng schema sau khi dừng tiến trình QA cũ của Tuần 9.
- Phân tích tĩnh Dart, 78 test Flutter, 23 test Node.js, 19 test xác thực và trò chơi, 7 test thách đấu và 4 test tích hợp chat với MySQL đều đạt. Test tự động xác minh gửi lại với cùng mã sau khi mất xác nhận, phân trang và nối lại, số chưa đọc đồng bộ giữa hai kết nối cùng tài khoản, cùng việc từ chối người ngoài cuộc và phiên hết hạn.
