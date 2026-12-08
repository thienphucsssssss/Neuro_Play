# Trưng bày huy hiệu trong Neuro Play

> Mẫu A đã được duyệt ngày 08/12/2026. Nền triển khai là Flutter, Node.js và MySQL trên nhánh có đợt Huy hiệu và migration 014.

**Mục tiêu** · Người chơi chọn tối đa ba huy hiệu đã mở khóa để hiện dưới tên mình trong Hồ sơ và để đối thủ nhìn thấy trong phòng Sudoku hoặc Caro. Mỗi huy hiệu tự hiển thị cấp cao nhất đã mở khóa.

## Hai bố cục

- **A · Một hàng icon dưới tên.** Hồ sơ và phòng đấu dùng cùng thứ tự ba icon. Hồ sơ của chủ tài khoản có nút “Trang trí huy hiệu”. Trong phòng, chạm dải huy hiệu để xem tên và cấp. [Ảnh các vị trí huy hiệu trên Discord](https://support.discord.com/hc/article_attachments/44421918716823) · [Hướng dẫn quản lý huy hiệu Discord](https://support.discord.com/hc/en-us/articles/44393096706583-How-to-Manage-Your-Discord-Profile-Badges)
- **B · Icon kèm nhãn cấp ở Hồ sơ.** Dưới tên là ba icon kèm chữ Đồng, Bạc, Vàng theo cấp thực tế của từng huy hiệu. Phòng chờ có thể dùng cùng cách trình bày. Khi bàn cờ mở, rút gọn thành một hàng icon để chừa chỗ cho bảng và bộ đếm giờ. [Ảnh Steam Achievement Showcase, hình 24](https://www.utupub.fi/server/api/core/bitstreams/c6493fa7-a7fc-4c37-8e62-0e6c7d115b55/content#page=56)

Đề xuất **A** vì nhận ra cùng một bộ huy hiệu ở cả hai nơi và ít chiếm chiều cao khi vào ván. Dùng hình lục giác và màu cấp có sẵn của Neuro Play.

## Luồng người chơi

1. Mở **Hồ sơ → Trang trí huy hiệu** từ dưới tên. Thấy ba vị trí, bản xem trước và danh sách huy hiệu đã mở khóa. Vị trí chưa dùng hiện nút thêm trong trình chỉnh.
2. Chọn, thay, bỏ và đổi thứ tự rồi bấm **Lưu**. Cho phép lưu 0–3 huy hiệu khác nhau. Người chơi mới có thể để trống hoặc trưng bày ngay huy hiệu đầu tiên. Những chỗ trống chỉ hiện trong trình chỉnh.
3. Ở phòng đấu chờ và lúc đang chơi, bên dưới tên mỗi người hiển thị các huy hiệu người đó đã lưu. Nếu chưa chọn huy hiệu thì dải này không chiếm chỗ. Dải có nhãn TalkBack đọc tên và cấp.
4. Cấp lấy từ máy chủ lúc tải Hồ sơ hoặc nhận bản cập nhật phòng. Ví dụ, đang trưng bày Kỷ Lục Gia Thiên Hạ cấp Bạc rồi mở khóa Vàng thì icon tự lên Vàng, vẫn giữ vị trí. Luồng nhận XP tiếp tục dùng biên nhận hiện tại.
5. Bỏ khung khỏi avatar, mục Cài đặt khung và dòng “Khung avatar vàng” trên Chi tiết/Lên cấp. Khung từng chọn chỉ là dữ liệu tương thích của bản cũ. Người chơi tự chọn bộ trưng bày vì các huy hiệu đã lưu sẽ được nhìn thấy trong trận.

## Công việc sau khi duyệt

### 1. Lưu lựa chọn và lấy cấp mới nhất

- [ ] Thêm migration sau 014 cho ba vị trí theo tài khoản. Dùng khóa duy nhất theo người dùng và vị trí, cùng khóa chống lặp huy hiệu. Lựa chọn chỉ lưu ID huy hiệu và thứ tự. Máy chủ lấy cấp cao nhất từ tiến độ hiện tại.
- [ ] Mở rộng `GET /api/badges/me` với `showcase`. Dùng `PUT /api/badges/me/showcase` với `{badgeIds: string[]}` để thay toàn bộ dải trong một giao dịch. Phần trả về tối giản gồm `badgeId,nameVi,icon,tier`. Kiểm tra giới hạn ba, tài khoản sở hữu, huy hiệu đang bật, danh sách rỗng và bấm lưu lặp. Điểm gợi ý và XP dùng các luồng hiện tại.
- [ ] Giữ trường và endpoint khung đời cũ tương thích trong thời gian cập nhật app. Flutter bản mới dùng dữ liệu trưng bày của API. Kiểm tra tài khoản đã từng đeo khung vẫn có toàn bộ huy hiệu và XP sau migration.

### 2. Hồ sơ Flutter

- [ ] Tái dùng `BadgeIcon` từ `app/lib/badges/badge_icon.dart` và mở trình chỉnh từ `app/lib/scores/profile_pane.dart`. Giữ vị trí trưng bày ngay dưới tên trong `profile_widgets.dart`. Giao diện bản mới dùng avatar thường; bộ sưu tập huy hiệu ở Hồ sơ vẫn vào được.
- [ ] Nối lưu, bỏ, xem trước và làm mới qua `badge_controller.dart` và `api_client.dart`. Giữ bản nháp khi lỗi mạng; làm mới dải theo tài khoản và cấp sau khi quay lại Hồ sơ. Kiểm tra tên dài, cỡ chữ 150% ở 360dp và vùng chạm.

### 3. Phòng đối kháng và nghiệm thu

- [ ] Mở rộng player view của `server/src/matches/store.ts` và DTO Flutter ở `app/lib/matches/match_api.dart`. Tải một lượt các vị trí và cấp theo hai thành viên trong snapshot phòng qua HTTP/Socket.IO hiện có. Trả riêng các huy hiệu được chọn; bộ sưu tập, tiến độ từng mốc và XP vẫn thuộc Hồ sơ riêng.
- [ ] Gắn dải dưới tên ở `app/lib/matches/match_screen.dart` và `app/lib/games/caro/duel/caro_duel_lobby.dart`. Hiển thị tại phòng chờ và bàn đấu. Hỗ trợ snapshot cũ chưa có trường trưng bày. Kiểm tra thứ tự dải khi tải lại hoặc kết nối lại, đồng thời giữ nguyên bộ đếm giờ, lượt đi và thông tin đối thủ.
- [ ] Trên hai giả lập Android, đăng nhập hai tài khoản, chuẩn bị một người có ba huy hiệu khác cấp và một người có ít hoặc chưa có huy hiệu. Đổi thứ tự, khởi động lại app, vào phòng Sudoku và Caro ở cả hai phía. Mở khóa Vàng cho một huy hiệu đang trưng bày, vào lại phòng để kiểm tra cả hai máy nhận cấp mới. Đối chiếu bản ghi MySQL, thử từ chối huy hiệu của tài khoản khác và xác nhận nhận XP đúng một lần.
