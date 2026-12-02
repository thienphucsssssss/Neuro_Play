# Neuro Play · Kế hoạch Tuần 9

## Mục tiêu và mốc bắt đầu

Triển khai **Thách đấu Sudoku 1 đấu 1** theo mục 5, 6, 7.8 và 9 của master plan. Hai tài khoản trên hai máy Android nhận cùng một đề, chơi đồng thời, xem tiến độ và nhận kết quả cùng ELO mới. Mốc bắt đầu là `develop` và tag `week-8` tại `3c19527`.

| Hạng mục | Đã có ở `week-8` | Việc Tuần 9 |
| --- | --- | --- |
| Sudoku | Máy chủ sinh đề từ seed, xác nhận từng nước đi và chấm điểm. Flutter có bàn chơi và ba mức độ khó. | Dùng chung bộ sinh đề, quy tắc nước đi, công thức tính điểm và thành phần bàn chơi. Mỗi người có bàn và tiến độ độc lập trong trận. |
| Phiên và kết nối | Express và Socket.IO dùng chung HTTP server. JWT và phiên MySQL được xác thực cho API. | Dùng cùng phiên cho Socket.IO. Lưu trạng thái trận trong MySQL để khôi phục khi kết nối lại. |
| Bảng xếp hạng và Hồ sơ | Điểm chơi đơn đã có trên bảng xếp hạng và Hồ sơ. | Thêm ELO thách đấu vào Hồ sơ và màn kết quả. Điểm trận được lưu trong kết quả thách đấu. |

## 1. Luồng trên Flutter

- Thêm mục **Thách đấu** từ Trang chủ. Người mời nhập tên tài khoản, chọn Dễ, Trung bình hoặc Khó và gửi lời mời. Người nhận có thể chấp nhận hoặc từ chối khi đang ở trong app. Người mời thấy trạng thái chờ, có thể hủy trước khi lời mời được chấp nhận. Khi mở lại app, tải từ máy chủ lời mời còn hiệu lực và trận đang tham gia.
- Hai người bấm **Sẵn sàng** rồi thấy đếm ngược 3 giây theo cùng thời điểm bắt đầu do máy chủ ấn định. Bàn chơi cho nhập số, xóa và ghi chú cục bộ. Mỗi người thấy thời gian, số lỗi của mình và số ô đối thủ đã điền đúng. Khi hoàn thành, thời gian và điểm của mình được chốt. Màn chờ cập nhật tiến độ đến khi có kết quả chung.
- Khi mất kết nối, hiển thị **Đang kết nối lại** và tạm dừng nhập số. Sau khi đồng bộ, khôi phục bàn, số lỗi và thời gian từ máy chủ. Đồng hồ trận tiếp tục tính trong khoảng mất mạng. Người chơi có thể chọn **Bỏ cuộc** qua hộp thoại xác nhận.
- Màn **Kết quả thách đấu** hiển thị Thắng, Thua, Hòa hoặc Trận đã hủy, điểm và thời gian từng người nếu đã hoàn thành, cùng thay đổi ELO của người đang xem. Tải lại ELO ở Hồ sơ sau trận. Các trạng thái có nhãn tiếng Việt và biểu tượng đi kèm. [Quy tắc giao diện](../DESIGN.md)

## 2. Hợp đồng HTTP và Socket.IO

- `POST /api/matches` tạo lời mời theo tên tài khoản và độ khó, có mã yêu cầu để gửi lại an toàn. `POST /api/matches/:id/accept` chấp nhận. Bổ sung lệnh từ chối, hủy lời mời và bỏ cuộc theo vai trò. `GET /api/matches` tìm lời mời còn hiệu lực và trận đang tham gia. `GET /api/matches/:id` trả trạng thái mới nhất và bàn của người đang đăng nhập. Máy chủ kiểm tra thành viên ở cả HTTP và Socket.IO.
- Socket.IO báo `match:invite`, `match:start`, `match:progress` và `match:result` trong phòng của tài khoản hoặc phòng riêng của trận. Client gửi `match:join`, `match:ready`, heartbeat và `match:move` có số thứ tự để nhận xác nhận. `match:finish` xác nhận lại yêu cầu hoàn thành dựa trên bàn mà máy chủ đã kiểm tra. Máy chủ lưu lượt hoàn thành ngay khi nước đi hợp lệ cuối cùng khớp lời giải, kể cả khi app đóng trước khi gửi `match:finish`. [Socket.IO Rooms](https://socket.io/docs/v4/rooms/)
- Sinh seed một lần và lưu trên máy chủ. `match:start` gửi cùng chuỗi 81 ô của đề và cùng `startsAt` cho hai tài khoản. Bản ghi trận giữ seed để tái tạo đề và lời giải khi cần. Cách này điều chỉnh payload của master plan vì seed và mã sinh đề có thể dùng để suy ra lời giải trong lúc thi đấu.
- Xác thực handshake bằng access token qua trường `auth`. Kiểm tra quyền và phiên cho lệnh thay đổi trạng thái, ngừng cấp sự kiện trận cho kết nối hết hạn hoặc đã bị thu hồi phiên. Flutter dùng luồng làm mới phiên hiện tại rồi kết nối lại. Mỗi bản cập nhật có phiên bản trạng thái. Client tải lại bản chụp khi kết nối lại, bỏ sự kiện cũ và gửi lại nước chưa được xác nhận bằng cùng số thứ tự và nội dung. Máy chủ xác nhận lại nước trùng, từ chối nước sai thứ tự hoặc khác nội dung. [Socket.IO Middleware](https://socket.io/docs/v4/middlewares/), [Socket.IO Delivery Guarantees](https://socket.io/docs/v4/delivery-guarantees/), [Flutter Socket.IO client](https://pub.dev/packages/socket_io_client)

## 3. Luật trận, lưu MySQL và ELO

- Thêm migration `005_realtime_matches.sql` với `users.elo` mặc định 1000, `matches`, `match_players` và `match_results`. Lưu seed, độ khó, trạng thái và mốc thời gian chung ở trận. Lưu bàn, nước đã xác nhận và lần hiện diện gần nhất của mỗi người. Lưu kết quả, điểm, thời gian và ELO trước/sau cho từng người với khóa duy nhất `(match_id, user_id)`. Mỗi tài khoản chỉ có một trận đã chấp nhận hoặc đang chơi. Dùng giao dịch khi chấp nhận để xử lý hai lời mời được chấp nhận đồng thời.
- Lời mời hết hạn sau 2 phút. Sau khi chấp nhận, hai người có 60 giây để sẵn sàng. Nếu một người mất kết nối trong lúc đếm ngược, quay lại màn chờ, yêu cầu người đó xác nhận lại và giữ hạn 60 giây ban đầu. Trận có một mốc hết giờ chung sau 20 phút chơi. Máy chủ kiểm tra các hạn dựa trên thời gian của máy chủ và xử lý các hạn đã qua khi khởi động lại.
- Máy chủ xác nhận ô được phép sửa, số thứ tự và lỗi theo quy tắc Sudoku hiện có. Tính thời gian từ `startsAt` đến nước hoàn thành được chấp nhận và tính điểm theo công thức `max(0, điểm tối đa − 2 × số giây − 50 × số lỗi)`. Nếu cả hai hoàn thành, so điểm giảm dần rồi so thời gian tăng dần. Bằng cả hai thì hòa.
- Trong trận, lệnh **Bỏ cuộc** của người chưa hoàn thành chốt phần thắng cho đối thủ. Người chưa hoàn thành gửi heartbeat mỗi 10 giây và có 45 giây kể từ lần hiện diện được ghi gần nhất để nối lại. Người hết thời hạn nối lại thua nếu đối thủ còn hiện diện hoặc đã hoàn thành. Nếu cả hai vắng mặt, chờ người còn trong thời hạn nối lại. Hủy trận nếu cả hai hết thời hạn. Khi hết giờ chung mà trận còn mở, người duy nhất đã hoàn thành thắng. Nếu cả hai chưa hoàn thành, hủy trận. Trận bị hủy hoặc hết hạn trước khi chơi giữ nguyên ELO.
- Trận có kết quả dùng ELO với `K = 32`. Tính kỳ vọng của A theo `E_A = 1 / (1 + 10^((R_B − R_A) / 400))`, dùng `S_A = 1, 0,5, 0` tương ứng Thắng, Hòa, Thua. Làm tròn `32 × (S_A − E_A)` một lần cho A và áp dụng phần đối dấu cho B. Chốt kết quả trong một giao dịch khóa trận và hai tài khoản theo thứ tự ID. Gửi `match:result` sau khi commit. Hai yêu cầu hoàn thành trùng nhau hoặc đến cùng tiến trình xử lý hết hạn phải trả về cùng kết quả đã chốt.

## 4. Kiểm thử và nghiệm thu

- **Node.js và MySQL** — chạy build và bộ kiểm thử trên cơ sở dữ liệu đã có dữ liệu Tuần 8 rồi nâng migration. Kiểm tra kết quả thắng, hòa, bỏ cuộc và hết hạn, xác thực với JWT hết hạn hoặc phiên bị thu hồi, yêu cầu trái quyền, nước trùng và sai thứ tự. Gửi đồng thời lệnh hoàn thành và lệnh xử lý hết hạn để xác minh mỗi người có đúng một bản ghi kết quả. Hai người cùng ELO 1000 phải lên 1016 và xuống 984 sau một trận thắng thua.
- **Flutter** — chạy phân tích tĩnh, kiểm thử và build APK. Kiểm tra lời mời, bàn chơi, đếm ngược, thông báo mất kết nối và kết quả. Thử đưa app xuống nền, mở lại hoặc kết nối bằng hai thiết bị cùng tài khoản để xác minh phiên chơi được nhận diện nhất quán.
- **Hai máy Android** — dùng hai giả lập hoặc một giả lập và một thiết bị thật với hai tài khoản. Mời, chấp nhận, sẵn sàng, so chuỗi 81 ô và `startsAt`, rồi chơi đến khi cả hai nhận kết quả. Đối chiếu điểm, thời gian, kết quả và ELO trên hai máy với MySQL. Lặp lại khi nối mạng trong và sau 45 giây, lúc cả hai mất mạng và lúc ngắt mạng sau khi hoàn thành. Xác nhận tài khoản thứ ba không truy cập được trận và điểm chơi đơn vẫn hiển thị đúng.
- **Bàn giao** — khi bắt đầu triển khai, tạo nhánh `codex/week-9-realtime-elo` từ `3c19527` và commit kế hoạch trước mã. Ghi kết quả kiểm thử hai máy và MySQL trước khi merge vào `develop` và gắn tag `week-9`.

## Giả định về phạm vi

Tuần 9 dùng Sudoku làm game thách đấu đầu tiên, mời qua tên tài khoản và chạy trên một tiến trình Node.js. ELO dùng chung cho ba mức Sudoku. Các mốc thời gian và hệ số ELO ở trên là thông số đề xuất cho bản đầu. Chat 1–1 thuộc Tuần 10 theo master plan.

## Kết quả nghiệm thu

- Build APK debug và chạy trên hai giả lập độc lập Android 16 (API 36). Mời, chấp nhận, sẵn sàng và điền hết đề trên cả hai máy. Đối chiếu đủ 81 ô đã hiển thị, cùng `startsAt` và tiến độ của đối thủ. Đóng rồi mở lại app của người được mời giữa trận. Ô đã nhập và số lỗi được giữ nguyên.
- Đối chiếu trận `26c96ee4-a715-44ca-8a6e-dac2c81c4bf5` với hai bản ghi `match_results`. Sau trận, Hồ sơ trên hai máy lần lượt hiện ELO 1016 và 984. Trận không tạo bản ghi điểm chơi đơn.

| Kết quả trên Android và MySQL | Thời gian | Lỗi | Điểm | ELO trước → sau |
| --- | ---: | ---: | ---: | ---: |
| Người mời thắng | 107 giây | 0 | 786 | 1000 → 1016 |
| Người được mời thua | 108 giây | 1 | 734 | 1000 → 984 |

- Tắt Wi-Fi và bật chế độ máy bay trên máy được mời trong trận kế tiếp. Sau hạn nối lại 45 giây, máy người mời nhận kết quả thắng. Khi mở lại mạng, máy người được mời nhận kết quả thua đã lưu. MySQL ghi lý do `disconnected` và thay đổi ELO tương ứng.
- Đóng app cả hai máy để hết hạn nối lại. Trận được hủy với lý do `no_contest` và ELO giữ nguyên. Trong một trận khác, người mời giải xong rồi đóng app. Khi đối thủ bỏ cuộc, kết quả vẫn giữ điểm của lượt hoàn thành.
- Nâng schema từ Tuần 8 khi đã có tài khoản. Số tài khoản giữ nguyên và ELO ban đầu là 1000. Chạy lại migration giữ ELO đã thay đổi. Build TypeScript, 23 test Node.js, 19 test tích hợp auth/game, 7 test tích hợp thách đấu với MySQL, phân tích tĩnh Dart và 73 test Flutter đều đạt.
