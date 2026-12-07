# Plan con Xếp hạng Bạn bè

## Mục tiêu

Thêm bộ lọc Bạn bè bên cạnh Toàn cầu trên màn Xếp hạng. Mỗi bảng dùng tiêu chí của trò chơi đã chọn và có thứ hạng riêng.

## Kiến trúc

Lưu quan hệ bạn bè hai chiều có xác nhận trong MySQL. API lọc theo người dùng và các quan hệ đã chấp nhận trước khi tính hạng. Flutter giữ các bộ lọc hiện tại khi chuyển phạm vi.

## Công việc

- [x] Tạo migration cho yêu cầu kết bạn với cặp người dùng chuẩn hóa và ràng buộc duy nhất. Thêm các thao tác gửi, chấp nhận, từ chối và hủy kết bạn. Chỉ hai người trong quan hệ được xem và cập nhật theo đúng vai trò.
- [x] Thêm tham số `scope=global|friends` vào API leaderboard. Với `friends`, lấy người dùng hiện tại và bạn bè đã xác nhận. Tính lại Top 3, thứ hạng, hạng liền trên và phân trang trong tập đó. Giữ mặc định `global` cho app cũ.
- [x] Thêm thanh Toàn cầu / Bạn bè vào Flutter và hành động quản lý bạn bè. Hiển thị lời mời kết bạn khi chưa có quan hệ và thông báo riêng khi bạn bè chưa có kết quả. Đổi tab phải hủy áp dụng phản hồi cũ.
- [x] Kiểm thử MySQL với lời mời chờ, đã chấp nhận và đã hủy. Thử kết bạn đồng thời, thử đọc/sửa từ tài khoản ngoài, đồng hạng và phân trang. Kiểm tra luồng trên hai Android bằng hai tài khoản thử nghiệm.

## Tiêu chí hoàn thành

Điểm người lạ và tài khoản đang chờ xác nhận vắng mặt khỏi bảng Bạn bè. Thứ hạng cá nhân và Top 3 đổi chính xác khi phạm vi đổi.