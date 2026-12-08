# Huy hiệu hiển thị trong Neuro Play

Danh mục có 40 huy hiệu và 120 cấp. Bản hiện tại hiển thị **35 huy hiệu và 105 cấp**. Tổng trên app là ba lần số huy hiệu đang bật. **99 cấp** là mức thấp nhất nếu phải ẩn cả bảy huy hiệu mà đặc tả cho phép. Vô Địch Liên Thắng (#31) và Hoàng Hữu Kết Giao (#40) có dữ liệu nên vẫn hiển thị.

| # | Huy hiệu đang ẩn | Lý do |
| --- | --- | --- |
| 35 | Quán Quân Tuần (`champion`) | Chưa lưu kết quả Top 3 Toàn cầu tại thời điểm chốt tuần. |
| 36 | Đế Vương Bảng Vàng (`top1`) | Chưa lưu vị trí hạng nhất khi đóng từng tuần hoặc tháng. |
| 37 | Kẻ Thăng Thiên (`climber`) | Biến động hiện tại là kết quả truy vấn. Cần thứ hạng đã chốt ở hai kỳ liên tiếp để trao thưởng một lần cho kỳ hiện tại. |
| 38 | Bá Chủ Đa Bảng (`all_boards`) | Chưa lưu Top 10 tuần theo từng trò để xác nhận thành tích ở nhiều bảng. |
| 39 | Thủ Lĩnh Tháng (`monthly`) | Chưa lưu kết quả Top 10 tại thời điểm chốt tháng. |

## Các huy hiệu bật lại sau rà soát

| # | Huy hiệu | Dữ liệu tính |
| --- | --- | --- |
| 5 | Tể Tướng Kỷ Luật | Đếm tuần đã chốt theo giờ Việt Nam. Dùng mục tiêu có hiệu lực trước 00:00 thứ Hai và các ván chơi đơn đã lưu của tuần đó, cùng phạm vi với biểu đồ Hồ sơ. Thay đổi đúng 00:00 áp dụng cho tuần mới. Lịch sử bắt đầu khi hệ thống lưu được mục tiêu. |
| 7 | Thiên Lôi Thần Tốc | Dùng thời gian dương của ván đã xác nhận. Mốc Sudoku Dễ, Vừa, Khó lần lượt dưới 360, 600, 900 giây. Rubik dưới 180 giây và Xếp hình dưới 120 giây. Caro chưa có mốc tốc độ chung. |
| 9 | Long Nhãn Tối Thượng | Điểm cao nhất của một ván đủ điều kiện, với các mốc 1.000, 1.500, 2.000 điểm. Mốc Vàng 2.000 được giữ theo đặc tả và rất khó đạt với công thức tính điểm hiện tại. |
| 11 | Chinh Phục Đỉnh Cao | Sudoku Khó, Xếp hình 4×4 và Cờ Caro Khó đấu máy. Dùng chế độ và độ khó đã được ghi nhận. |
