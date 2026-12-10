# Xoay Rubik trực tiếp

Áp dụng cho Luyện tập 3×3 và Rubik 3×3 Xếp hạng trên Flutter Android.

## Tương tác

- Bắt đầu trên khối và vuốt để xoay hàng hoặc cột theo góc nhìn hiện tại. Chạm nhẹ hoặc hủy cử chỉ giữ nguyên thế khối.
- Kéo từ vùng trống để đổi góc nhìn. Số nước giữ nguyên.
- Xoay cả tầng ngoài lẫn tầng giữa. Một lượt vuốt đủ dài gửi một nước xoay và phát hoạt ảnh sau khi thả tay. Xếp hạng xác nhận nước đi qua API hiện có.
- Đặt các nút chọn mặt và chọn chiều xoay trong mục “Ký hiệu xoay” mặc định thu gọn.

## Triển khai

1. Trong `app/assets/rubik/viewer.js`, nhận điểm chạm trên khối và xác định trục từ hướng vuốt trên màn hình. Dùng raycast trong hệ tọa độ của khối để theo đúng góc hiện tại. Tách thao tác xoay tầng khỏi thao tác đổi góc nhìn. Kiểm tra bốn hướng, góc nhìn thay đổi, chạm nhẹ, hủy, và thao tác khi đang xoay.
2. Trong `app/lib/games/rubik/cube.dart` và `server/src/rubik/ranked-rules.ts`, biểu diễn tầng giữa bằng M, E, S. Quy đổi trạng thái về hệ màu tâm cố định trước khi gửi bộ giải. Renderer quay hệ trục của khối để hình trên màn hình phản ánh nước xoay tầng giữa. Kiểm tra nước nghịch đảo, khớp dữ liệu Flutter/Node.js và tính đúng một nước Xếp hạng. Dùng cột `last_move` hiện có.
3. Dùng chung phần điều khiển ký hiệu trong `cube_practice_screen.dart` và `cube_ranked_screen.dart`. Giữ nút Hoàn tác của Luyện tập và thao tác đồng bộ ván Xếp hạng. Kiểm tra mục ký hiệu thu gọn khi mở màn và có thể mở lại.
4. Chạy kiểm thử Flutter và Node.js, build APK Android qua USB. Kiểm tra trên Samsung A15 rằng vuốt khối tăng số nước một lần, kéo nền chỉ đổi góc nhìn, Hoàn tác phục hồi thế khối và Xếp hạng xác nhận từ máy chủ.

## Kết quả kiểm thử

- Samsung A15 qua USB, bản Android kiểm thử cài song song. Luyện tập ghi đúng một nước cho mỗi lượt vuốt tầng ngoài hoặc tầng giữa. Hoàn tác đưa số nước về 0 và khôi phục ảnh khối 3D. Kéo nền đổi góc nhìn khi số nước vẫn là 0.
- Xếp hạng trên MySQL kiểm thử ghi lần lượt R, M′ và F. Giao diện và số nước lưu trong MySQL lần lượt khớp 1, 2 và 3. Nước F đi qua mục Ký hiệu xoay. Kéo nền trước khi chơi giữ số nước và dữ liệu MySQL ở 0.
- 155 kiểm thử Flutter và 48 kiểm thử Node.js đạt. Kiểm thử tích hợp Xếp hạng xác nhận gửi lại cùng nước tầng giữa có tính lũy đẳng và bộ giải vẫn dùng được sau khi đảo nước. Flutter analyze và build APK Android đạt.
