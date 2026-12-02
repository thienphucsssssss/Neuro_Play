# Kế hoạch 2 · Bảng xếp hạng ELO Sudoku

> Mẫu 3 đã được duyệt. Khi triển khai, dùng `superpowers:executing-plans` và kiểm thử từng hạng mục.

**Mục tiêu** — Xem thứ hạng, ELO và vị trí của chính mình trong mục thách đấu Sudoku.

**Kiến trúc** — Node.js xếp hạng bằng `users.elo` đã cập nhật từ các trận. Flutter dùng các thành phần phân trang và avatar của màn xếp hạng hiện tại để dựng một màn riêng trong Sudoku.

**Căn cứ** — Thách đấu và dữ liệu ELO hiện có ở [kế hoạch Tuần 9](week-9-realtime-elo-plan.md). Dùng khoảng cách, kiểu hàng và nhãn trợ năng của [DESIGN.md](../DESIGN.md).

## Quy tắc và bố cục đề xuất

- Mở qua **Sudoku → Thách đấu 1 đấu 1 → Bảng ELO**. Thẻ trên cùng hiển thị **Hạng của bạn** và **ELO hiện tại**. Danh sách bên dưới có hạng, avatar nếu có, tên hiển thị và ELO bên phải.
- Dùng ELO hiện tại và xếp giảm dần. Hai người có cùng ELO chia sẻ cùng hạng, ví dụ `1, 1, 3`. Trong nhóm đồng hạng, sắp theo ID để phân trang ổn định khi dữ liệu giữ nguyên.
- Đề xuất chỉ xếp người đã có ít nhất một kết quả Sudoku tính ELO với trạng thái thắng, thua hoặc hòa. Người mới vẫn thấy ELO khởi điểm và thông báo **Chơi một trận để có hạng**. Một trận bị hủy không tạo hạng.
- Trang gồm 20 người. Phản hồi luôn cho biết hạng của chính mình dù người chơi nằm ngoài trang đang xem. Khi kéo làm mới, lấy lại thứ hạng và bắt đầu từ trang đầu. Tab **Xếp hạng** hiện tại vẫn phục vụ điểm ván chơi đơn.
- **Mẫu 3 · Chess.com.** Hàng hạng, tên và điểm rating rõ ràng. Áp dụng cột ELO bên phải và thêm thẻ hạng cá nhân theo theme Neuro Play. [Ảnh trực tiếp](https://images.chesscomfiles.com/uploads/v1/images_users/tiny_mce/JackRodgers/phptRaNAh.png) · [Nguồn Chess.com](https://www.chess.com/news/view/hikaru-nakamura-breaks-rating-record-chesscom-blitz)

## Hạng mục triển khai

1. **Truy vấn.** Tạo `server/src/scores/elo-query.ts`. Tái sử dụng `users`, `matches` và `match_results`. Dùng `RANK()` cho hạng công khai và vị trí độc lập cho phân trang. Lấy kết quả trang và hạng cá nhân từ cùng lần đọc. Kiểm tra hai tài khoản đồng hạng, tài khoản không có trận hợp lệ, hạng cá nhân ngoài 20 và trang cuối.
2. **API.** Thêm `GET /api/leaderboard/elo?page=1` vào `server/src/scores/router.ts`. Phản hồi `{ entries, me, nextPage }`. Mỗi hàng gồm `userId`, `displayName`, `avatarUrl`, `rank`, `elo`. `me` là `null` khi chưa có hạng. Kiểm thử JWT, tham số trang sai và thứ hạng đổi sau chốt trận. Tái sử dụng schema hiện có và giữ API điểm cũ tương thích.
3. **Flutter.** Thêm màn ELO ở `app/lib/matches/elo_leaderboard_screen.dart`, mô hình và lời gọi trong `app/lib/matches/match_api.dart`, `app/lib/core/api_client.dart`. Mở màn từ sảnh `match_screen.dart`. Dùng `ScorePaging` và `EloBadge`, hiển thị đủ trạng thái tải, rỗng, lỗi và làm mới. Kiểm thử nhãn hạng/ELO cho TalkBack, mục hạng cá nhân ngoài trang đầu và hành vi mở bảng từ Sudoku.
4. **Nghiệm thu.** Chạy test Node.js, `test:auth`, `test:matches`, `dart analyze` và `flutter test`. Chơi một trận thực tế với hai tài khoản Android, làm mới bảng và đối chiếu hạng/ELO với `users.elo` và `match_results` trong MySQL.

## Kết quả kiểm thử

- Trên giả lập Android API 36, tài khoản mới thấy ELO 1.000 và trạng thái chưa có hạng. Hai tài khoản dùng cùng đề trong trận thử. Khi một người bỏ cuộc, bảng cập nhật thành hạng 1 với 1.016 và hạng 2 với 984. Kết quả, điểm và hạng khớp với MySQL.
- Trận chạy giữa ứng dụng trên một giả lập và một client Socket.IO dùng cùng API. Giả lập thứ hai báo lỗi System UI trong lúc đăng nhập.
