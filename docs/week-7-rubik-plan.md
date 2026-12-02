# Neuro Play · Kế hoạch Tuần 7

> Đây là kế hoạch ban đầu cho màn chơi Rubik 3D. Phạm vi phát hành `week-7` được cập nhật theo yêu cầu Quét và giải khối 3×3, gồm chụp và xác nhận sáu mặt, nhập tay, giải trên máy chủ và phát lời giải. Xem [tài liệu triển khai và kết quả nghiệm thu](rubik-scan-solve.md).

## Mục tiêu và mốc bắt đầu

Hoàn thành mô hình Rubik 3×3 và màn chơi 3D trên Android theo mục 7.5 và 9 của master plan. Người chơi mở **Khối lập phương 3D** từ nhóm **Suy luận logic**, xoay góc nhìn, xoay từng lớp ngoài và xáo trộn để tự giải. Mốc bắt đầu là `develop` và tag `week-6` trên GitHub tại `cc38bd0`. Khi triển khai, tạo nhánh `codex/week-7-rubik` từ mốc này và commit kế hoạch trước các thay đổi mã nguồn.

Tuần 7 tập trung vào chơi cục bộ. Bộ giải, kiểm tra khả năng giải của trạng thái nhập từ bên ngoài và phát từng bước lời giải thuộc Tuần 8. Quét camera thuộc Tuần 11.

## 1. Mô hình Rubik bằng Dart

- Đặt logic độc lập với giao diện trong `app/lib/games/rubik/`. Biểu diễn 54 ô màu theo thứ tự mặt `U R F D L B`, mỗi mặt theo hàng từ trái sang phải và từ trên xuống dưới khi nhìn thẳng vào mặt đó. Ghi quy ước trục, chiều xoay và hướng đánh số của từng mặt ngay cạnh mô hình. Ký hiệu mặt và màu tâm giữ nguyên theo khối, độc lập với góc nhìn camera.
- Hỗ trợ 18 nước hợp lệ từ sáu mặt `U D L R F B`, mỗi mặt có xoay 90° theo chiều kim đồng hồ khi nhìn thẳng vào mặt, xoay ngược (`'`) hoặc xoay 180° (`2`). Tính hoán vị từ tọa độ nguyên của ô và hướng pháp tuyến để cập nhật cả mặt đang xoay và các dải ô kề. Kiểm tra dạng lệnh trước khi áp dụng.
- Khởi tạo ở trạng thái đã giải để người chơi thử thao tác. **Xáo trộn** tạo 20 nước hợp lệ từ khối đã giải, tránh lặp hai nước liền trên cùng một mặt và sinh lại nếu kết quả tình cờ đã giải. Cho phép cấp seed trong test. Sau khi xáo, bộ đếm bắt đầu ở 0. **Hoàn tác** áp dụng nước nghịch đảo của nước chơi cuối và giảm bộ đếm. **Đặt lại khối** đưa 54 ô về trạng thái đã giải và xóa lịch sử. **Đặt lại góc nhìn** chỉ đổi camera.
- Phát hiện đã giải sau nước đi dựa trên sáu mặt đồng màu. Chỉ báo hoàn thành khi người chơi thực sự đưa khối về trạng thái đã giải. Giữ trạng thái và lịch sử trong phiên màn chơi để có thể tải lại WebView. Ván Rubik Tuần 7 chạy cục bộ sau khi người chơi vào Trang chủ theo luồng đăng nhập hiện có.

## 2. Three.js trong Flutter WebView

- Thử trước một scene nhỏ trên giả lập Android hiện có để xác nhận `webview_flutter` tải được asset cục bộ, cầu nối nhận được thông điệp hai chiều và WebView hỗ trợ WebGL 2. Sau khi kiểm tra, chốt phiên bản tương thích với Flutter SDK và Android `minSdk` của dự án. Đóng gói HTML, JavaScript, bản Three.js đã ghim phiên bản và giấy phép cùng APK. Màn Rubik dùng tài nguyên đi kèm app để chơi qua màn đã mở khi mất mạng. [Flutter WebViewController](https://pub.dev/documentation/webview_flutter/latest/webview_flutter/WebViewController-class.html), [Three.js WebGLRenderer](https://threejs.org/docs/pages/WebGLRenderer.html)
- Dựng khối 3×3×3 từ 27 vị trí, trong đó 26 khối ngoài nhìn thấy được, với 54 ô màu trên bề mặt. Khi thực hiện một nước, xoay các khối của lớp quanh trục tương ứng, đưa hình học về đúng lưới, rồi hiển thị từ trạng thái Dart. Thử mốc 220 ms cho một lần xoay, tinh chỉnh trên giả lập và chuyển trạng thái tức thì khi Android bật giảm chuyển động.
- Kéo ở vùng trống để xoay camera quanh khối. Khi bắt đầu kéo trên khối, dùng raycasting xác định ô chạm và hướng kéo để chọn lớp ngoài hợp lệ. Cử chỉ thiếu khoảng cách hoặc không xác định được lớp sẽ không đổi trạng thái. Luôn có điều khiển Flutter để chọn bất kỳ mặt nào rồi xoay thuận, xoay ngược hoặc xoay 180°, kể cả các mặt khuất. [Three.js Raycaster](https://threejs.org/docs/pages/Raycaster.html)
- Kích hoạt hàng **Khối lập phương 3D** đang ghi “Sắp có” trên Trang chủ. Giữ điều khiển, bộ đếm và phản hồi tiếng Việt ở Flutter. Dùng accent của Rubik cho điều khiển, giữ màu sáu mặt theo quy ước của khối. Mục tiêu chạm tối thiểu 48dp. Cung cấp mô tả bằng chữ cho mặt được chọn và nước đi vừa thực hiện để dùng với TalkBack. [DESIGN.md](../DESIGN.md), [STYLE.md](../STYLE.md)

## 3. Đồng bộ Flutter và WebView

- Flutter giữ trạng thái khối và lịch sử. WebView phụ trách hình ảnh, camera và báo ý định xoay từ cử chỉ. Cả nút Flutter và cử chỉ dùng chung luồng xử lý nước đi trong Dart.
- Định nghĩa thông điệp JSON cho `ready`, `moveRequested`, `rendered` và `error` từ WebView, cùng `syncState`, `animateMove` và `resetCamera` từ Flutter. Mỗi phiên tải có ID riêng. Với thay đổi khối, Flutter gửi số thứ tự cùng trạng thái 54 ô sau nước đi. WebView xác nhận đúng số thứ tự khi hiển thị xong. Flutter kiểm tra kiểu dữ liệu, nội dung nước đi, phiên tải và số thứ tự trước khi xử lý. WebView chỉ mở asset Rubik đã đóng gói, không nhận thông tin đăng nhập.
- Mỗi lần chỉ chạy một hoạt ảnh xoay. Nếu hết thời gian chờ hoặc mất WebGL context, hiện thông báo và nút **Tải lại khối 3D**. Khi WebView sẵn sàng trở lại, gửi toàn bộ 54 ô hiện tại từ Dart và tiếp tục từ số thứ tự đã lưu. Bỏ qua thông điệp của phiên cũ để tránh áp dụng lặp sau khi mở lại WebView.

## 4. Nghiệm thu và bàn giao

- **Unit test Dart** — xoay từng mặt bốn lần, áp dụng nước và nghịch đảo, kiểm tra `R2` tương đương `R R`, và đối chiếu một hoán vị có các ô được đánh số riêng để phát hiện xoay sai chiều hoặc đảo dải ô kề. Kiểm tra bảo toàn 54 ô và sáu tâm, chuỗi xáo tái lập được, hoàn tác, đặt lại và nhận biết đã giải.
- **Test Flutter** — mục Rubik mở được từ Trang chủ. Kiểm tra điều khiển, bộ đếm, hoàn tác, trạng thái tải/lỗi và khả năng đồng bộ lại với cầu nối giả, kể cả phản hồi lặp hoặc đến từ phiên đã đóng. Chạy `flutter analyze`, `flutter test` và build APK debug.
- **Giả lập Android** — thử xoay camera, kéo để xoay lớp, dùng nút xoay các mặt khuất và tái hiện một chuỗi nước rồi hoàn tác. So khớp màu các mặt với trạng thái Dart sau chuỗi dài. Kiểm tra xáo trộn, đặt lại góc nhìn, đổi hướng màn hình hoặc quay lại sau khi app xuống nền, tải lại WebView, mất mạng sau khi vào Trang chủ và chế độ giảm chuyển động. Kiểm tra TalkBack và màn hình hẹp. Mở lại Sudoku, Xếp hình và Cờ Caro để kiểm tra hồi quy điều hướng.
- Ghi lại kết quả nghiệm thu trước khi merge vào `develop` và tạo tag local `week-7` ở cuối đợt triển khai.
