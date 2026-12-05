# Kế hoạch · Điểm danh, thưởng chuỗi và mở gợi ý

> Đã duyệt mẫu 1 cho Trang chủ và ngọn lửa, mẫu 2 cho bảng điểm danh, mẫu 3 cho nút gợi ý Sudoku.

**Mục tiêu** — Người chơi chủ động điểm danh, nhận thêm điểm khi duy trì chuỗi và dùng điểm để mở gợi ý Sudoku. Cùng một tài khoản thấy cùng số dư và chuỗi trên các thiết bị.

**Hiện trạng** — `PracticeProgress` tính chuỗi luyện Sudoku từ những ván hoàn thành lưu trên thiết bị. Trong ván Sudoku, Flutter hiện đánh dấu ô và hiện giải thích cục bộ ngay khi nhấn **AI Coach**, rồi mới hỏi máy chủ để bổ sung diễn giải. Cả hai phần hiển thị cần đợi máy chủ xác nhận mở gợi ý sau khi có điểm thưởng.

## Quy tắc

| Hành động | Điểm thưởng |
| --- | ---: |
| Điểm danh lần đầu trong ngày | +10 |
| Duy trì đến ngày thứ 3 của chuỗi | +15 thêm vào điểm ngày |
| Duy trì đến ngày 7, 14, 21 và các mốc bội số của 7 | +30 thêm vào điểm ngày |
| Mở một gợi ý trên trạng thái hiện tại của ván Sudoku | −5 |

- Tài khoản bắt đầu với 0 điểm. Mốc ngày là 00:00 giờ Việt Nam (`Asia/Ho_Chi_Minh`, UTC+7), theo giờ máy chủ. Chuỗi từ hôm qua còn hiệu lực đến hết hôm nay. Bỏ trọn một ngày thì lần điểm danh tiếp theo bắt đầu chuỗi mới ở ngày 1. Số dư tích lũy được giữ khi chuỗi đứt. Điểm danh lại cùng ngày trả trạng thái đã nhận và mức thưởng của lần đó.
- Điểm thưởng dùng để mở gợi ý, XP dùng để lên cấp, ELO dùng để xếp hạng thách đấu. Chuỗi điểm danh bắt đầu từ lần nhận điểm đầu tiên. Chuỗi luyện tập vẫn mang nhãn **Chuỗi luyện Sudoku** ở khu vực tiến độ ván. Quy tắc nhiệm vụ và huy hiệu dự kiến có trong [plan nhiệm vụ ngày](post-week-12-daily-missions-plan.md).
- Đề xuất áp dụng trước cho **AI Coach trong Sudoku chơi đơn**, gồm giải thích, đánh dấu ô, các số có thể điền và **Xem số**. Sau khi đã mở, xem lại cùng trạng thái bàn hoặc bấm **Xem số** dùng cùng lượt. Đánh dấu lỗi từ thao tác nhập số là phản hồi của ván. Khi bàn có lỗi cần sửa, Coach chỉ nhắc sửa ô đã báo lỗi trước khi xin gợi ý, không tìm hoặc tô thêm ô.
- Khi thiếu điểm cho lượt mới, cho mở bảng điểm danh ngay trong ván. Nếu đã điểm danh, hiển thị số dư, giá và thời điểm nhận điểm tiếp theo. Gợi ý đã mở vẫn xem lại được kể cả khi số dư còn dưới 5. Lỗi mạng trước xác nhận chỉ hiển thị trạng thái thử lại. Nếu GroqCloud chậm hoặc lỗi sau xác nhận, dùng diễn giải đã kiểm tra của máy chủ trong cùng lượt mở.

## Bố cục và chuyển động

- **Trang chủ** có một khối điểm danh nhỏ cạnh nội dung hằng ngày. Hiển thị ngọn lửa, **N ngày điểm danh**, **Điểm thưởng**, mốc kế tiếp và nút ghi số điểm sẽ nhận, ví dụ **Điểm danh +10**. Sau khi nhận, hiển thị **Đã điểm danh hôm nay**. Lịch hiển thị ngày đã nhận và dùng chữ hoặc dấu đi kèm màu ở mốc thưởng.
- **Trong Sudoku** hiện nút **Gợi ý · 5 điểm** và số dư. Khi thiếu điểm, mở bảng điểm danh từ đây rồi quay lại đúng bàn đang chơi. Vùng giải thích chỉ hiện sau khi đã xác nhận mở gợi ý.
- **Ngọn lửa** chuyển từ trạng thái tĩnh sang nảy nhẹ với hai nhịp vươn của lõi lửa và vài tia lửa tắt dần, khoảng 700 ms khi điểm danh thành công. Mốc bonus tăng cường quầng sáng và nhãn `+15` hoặc `+30`. Kết thúc ở trạng thái tĩnh, vẽ bằng Flutter, tôn trọng giảm chuyển động hệ thống và thông báo kết quả một lần bằng TalkBack. Dùng phông, vai trò màu và vùng chạm tối thiểu 48 dp trong [DESIGN.md](../DESIGN.md) và [STYLE.md](../STYLE.md).

### Mẫu tham khảo

1. **Duolingo · Ngọn lửa và số ngày làm điểm nhấn.** Một hàng bảy dấu ngày dưới bộ đếm, thưởng chuỗi thể hiện bằng lửa vươn lên và tia sáng tắt dần. Hợp với thẻ Trang chủ gọn và hiệu ứng mốc thưởng. [Ảnh màn streak](https://pbs.twimg.com/media/FN5Q-CDXMAklkIn?format=jpg&name=large) · [Thiết kế animation của Duolingo](https://blog.duolingo.com/streak-milestone-design-animation/)
2. **Madden NFL Mobile · Lịch nhận thưởng 7 ngày.** Mỗi ngày có ô thưởng riêng. Làm nổi ô hôm nay và hai mốc 3, 7 trong bảng mở từ Trang chủ hoặc trong ván. Hợp khi muốn nhìn thấy phần thưởng trước khi điểm danh. [Ảnh lịch](https://media.contentapi.ea.com/content/dam/ea/madden-nfl/madden-nfl-25-mobile/news/first-snap-event/common/first-snap-ticket-rewards.jpg.adapt.320w.jpg) · [Nguồn EA](https://forums.ea.com/discussions/madden-nfl-mobile-en/madden-nfl-25-mobile-gridiron-notes-/8982558)
3. **Wordscapes · Số dư và giá gợi ý cạnh bàn chơi.** Hiện số dư gần bảng Sudoku và ghi ngay **Gợi ý · 5 điểm** trên nút. Hợp để biết chi phí trước khi bấm. [Ảnh trong ván](https://d2duuy9yo5pldo.cloudfront.net/peoplefun/6a51d26a-8df9-48ea-9d16-0c16af83cf28.jpeg) · [Cách dùng điểm theo PeopleFun](https://peoplefun.helpshift.com/hc/en/8-ws-search/faq/328-what-are-coins-used-for/?l=en&p=android&s=wordscapes-faq-s)

Giao diện dùng biểu tượng và màu riêng của Neuro Play.

## Hạng mục triển khai

### 1. Lưu và nhận điểm danh

- [ ] Thêm `server/sql/007_reward_events.sql`, `server/src/rewards/store.ts` và `server/src/rewards/router.ts`. Dùng một bảng nhật ký điểm theo tài khoản, khóa chính `(user_id, event_key)`, chênh lệch điểm có dấu và chi tiết biên nhận. Dùng khóa `checkin:YYYY-MM-DD` cho điểm danh. Dùng `transact` và khóa hàng tài khoản trong mọi thao tác đổi điểm. Lấy số dư từ tổng chênh lệch trong nhật ký.
- [ ] Nối API vào `server/src/app.ts`. `GET /api/rewards` trả `{ localDate, nextCheckInAt, balance, streak, claimedToday, checkInPoints, hintCost, days, nextBonusDay }`. `checkInPoints` là tổng điểm có thể nhận hôm nay, bằng 0 khi đã nhận. `days` có tối đa bảy ngày gần nhất với `{ date, claimed, bonusPoints }`. `POST /api/rewards/check-in` nhận `{ localDate }`, trả cùng trạng thái và `{ awarded, basePoints, bonusPoints, alreadyClaimed }` trong trường `claim`. Cả hai dùng xác thực hiện tại và `Cache-Control: no-store`. Trường `awarded` chỉ dương khi có giao dịch mới, giúp hai thiết bị cùng nhấn chỉ có một lần nhận và một lần chạy hiệu ứng. Yêu cầu cho ngày đã qua trả `409` kèm trạng thái mới để tránh nhận điểm ngày sau từ thao tác thử lại.
- [ ] Thêm migration vào bộ khởi tạo `server/integration/auth.mjs`. Kiểm tra ngày 1, 3, 7, 14, giao ngày Việt Nam, bỏ một ngày, gửi lại và hai thiết bị cùng nhận. Đối chiếu số dư từ API với nhật ký MySQL.

### 2. Mở gợi ý Sudoku bằng điểm

- [ ] Mở rộng `POST /api/games/sudoku/coach` trong `server/src/sudoku/router.ts` và dùng lại kiểm tra trạng thái bàn trong `server/src/sudoku/store.ts`. Xác thực chủ ván, trạng thái, `moveNo` và căn cứ gợi ý trước khi ghi nợ. Kiểm tra lại `moveNo` dưới cùng giao dịch ghi nợ để một nước đi đồng thời không làm mất điểm cho bàn cũ. Thiếu điểm trả `409` với `code: insufficient_reward_points`, `balance` và `hintCost`. Giữ mã lỗi bàn cũ hiện tại riêng với trường hợp thiếu điểm.
- [ ] Ghi nợ đúng một lần theo `sudoku:<sessionId>:<moveNo>` và lưu bước gợi ý đã xác minh trong biên nhận. Trả bước đã mở và số dư khi thử lại cùng trạng thái, kể cả khi yêu cầu sau chọn ô khác. Không tính điểm cho yêu cầu sai, ván của người khác hoặc bàn đã thay đổi. Gọi GroqCloud sau khi MySQL commit để khóa tài khoản không phải chờ mạng. API thành công trả `{ hint, source, explanation, balance, charged }`. Giữ giới hạn yêu cầu hiện tại và cập nhật thông báo khi hết lượt gọi.
- [ ] Kiểm tra hai yêu cầu cùng mở một bước, thử lại sau khi mất phản hồi, hai ván tiêu đồng thời khi chỉ đủ điểm một lần, và GroqCloud lỗi sau khi mở. Đối chiếu mỗi bước đã mở với đúng một dòng `−5`.

### 3. Màn Flutter và kiểm thử Android

- [ ] Thêm `app/lib/core/rewards_api.dart`, một thẻ dùng lại ở Trang chủ và bảng điểm danh trong ván. Nối `app/lib/core/api_client.dart`, `app/lib/game_home.dart`, `app/lib/sudoku/sudoku_coach.dart` và `app/lib/sudoku/sudoku_screen.dart`. Làm mới khi mở màn, sau khi nhận hoặc tiêu điểm và khi app trở lại nền trước. Chặn phản hồi cũ ghi đè số dư mới hoặc lọt sang tài khoản khác. Giữ nguyên bàn khi đóng bảng điểm danh.
- [ ] Chỉ đánh dấu ô, hiện diễn giải hoặc mở số dựa trên bước đã mở từ server. Dựng vùng đánh dấu từ bước trả về và bàn hiện tại. Vô hiệu nút khi yêu cầu đang chạy và giữ ổn định trạng thái bàn đến khi có kết quả. Nếu phản hồi bị mất, hiện **Thử lại** cho đúng lượt rồi khôi phục từ biên nhận phía máy chủ.
- [ ] Kiểm thử widget cho đủ/thiếu điểm, nhận thưởng hai lần, xem lại gợi ý, lỗi mạng, chuyển tài khoản và giảm chuyển động. Chạy `npm.cmd run build`, `npm.cmd test`, `npm.cmd run test:auth`, `dart analyze` và `flutter test`.
- [ ] Build APK debug. Trên giả lập Android, đi từ 0 điểm → nhận 10 → mở gợi ý còn 5 → xem lại giữ 5. Dùng dữ liệu thử để kiểm tra hiệu ứng thưởng ngày 3 và 7, đứt chuỗi, kết nối lại và đồng bộ tài khoản. So số dư, ngày điểm danh và lượt gợi ý với MySQL.

## Kết quả nghiệm thu

- Android API 36, tài khoản mới có 0 điểm. Nút gợi ý mở bảng điểm danh, cùng bàn Sudoku nhận được gợi ý sau khi điểm danh. **Xem số** và **Xem lại gợi ý** giữ số dư 5. MySQL ghi một lần `+10` và một lần `−5`.
- Tài khoản thử có sáu ngày điểm danh bắt đầu với 75 điểm. Điểm danh ngày 7 qua Trang chủ cộng 40 điểm gồm 30 thưởng chuỗi, lên 115. Gửi lại cùng ngày cộng 0. Bản APK cuối hiển thị lại đúng chuỗi 7 ngày và số dư sau khi mở lại.
- Ngày 3, chuỗi đứt, đổi ngày Việt Nam và yêu cầu đồng thời được kiểm tra tự động. Kiểm thử widget xác nhận có tia lửa khi nhận thưởng, chế độ giảm chuyển động, thao tác quay lại khi yêu cầu đang chạy và thử lại khi mất phản hồi sau ghi nợ. Luồng Android dùng hai tài khoản thử trên cùng giả lập, với schema MySQL thử nghiệm.
- `dart analyze` sạch. Đã qua 92 kiểm thử Flutter, 34 kiểm thử Node.js và 24 kiểm thử tích hợp API/MySQL. Build APK debug thành công.
