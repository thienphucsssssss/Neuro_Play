# Neuro Play · Kế hoạch Tuần 6

## Mục tiêu và mốc Git

Đưa Xếp hình và Caro vào bảng xếp hạng cùng Sudoku. Trang chủ, Xếp hạng và Hồ sơ là ba màn chính. Mốc bắt đầu là `develop` và tag `week-5` trên GitHub tại commit `9d885ea`. Lưu tài liệu trên `feature/week-6-leaderboard` trước khi sửa mã.

## Chơi xếp hạng và lưu điểm

- Tách **Xếp hạng** và **Luyện tập** cho Xếp hình và Caro. Luyện tập giữ gợi ý Xếp hình và hoàn tác Caro Tuần 5. Xếp hạng dùng phiên máy chủ và hạn chế trợ giúp. Caro vẫn có xem lại ván vừa hoàn thành.
- Mở `POST /api/games/{puzzle|caro}/new`, `/move` và `/submit` sau xác thực. Xếp hình chọn `size` 3 hoặc 4, ánh xạ thành `easy` hoặc `hard`. Caro chọn `easy`, `medium` hoặc `hard`. Khi tạo phiên, trả ID chuỗi và bàn. Nước đi nhận `{sessionId, moveNo, cellIndex}` và trả bàn, số bước hoặc số nước, thời gian và kết quả nếu đã kết thúc. Caro tính nước O bằng Minimax trong worker và xác nhận cả lượt. Nộp nhận `{sessionId}` và trả điểm lưu trong MySQL.
- Migration `004_ranked_games.sql` thêm tiến độ cho hai trò và tái sử dụng `game_sessions`, `scores`. Cùng số thứ tự và cùng ô ở nước gần nhất trả cùng xác nhận. Sai thứ tự hoặc đổi nội dung trả `409`, nước trái luật trả `422`, phiên ngoài tài khoản trả `404`. Caro tính ngoài transaction rồi xác minh lại phiên trước khi ghi. Nộp đồng thời chỉ có một hàng điểm.
- Máy chủ đo thời gian đến nước kết thúc. Điểm Xếp hình là `max(0, điểm_gốc - 2 × giây - 5 × bước)` với gốc 1000/2000 cho 3×3/4×4. Điểm Caro thắng là `max(0, điểm_gốc - 2 × giây)` với gốc 1000/1500/2000. Hòa và thua lưu 0 điểm ở lịch sử. Chỉ ván thắng Caro đủ điều kiện lên bảng. Dữ liệu chơi cục bộ Tuần 5 không nhập hồi tố.
- Flutter chỉ áp dụng nước đã xác nhận, giữ yêu cầu nước gần nhất để thử lại và tự nộp khi máy chủ báo ván kết thúc. Hiển thị điểm cùng trạng thái đã lưu sau khi nộp thành công.

## Bảng xếp hạng, Trang chủ và Hồ sơ

- `GET /api/leaderboard?game=&difficulty=&period=&page=` lọc Sudoku, Xếp hình và Caro theo mức và kỳ Tuần, Tháng, Toàn thời gian. Dùng giờ Việt Nam, tuần từ thứ Hai và mốc kết thúc ván. Lấy kết quả tốt nhất mỗi người, theo điểm giảm, thời gian tăng, thời điểm kết thúc tăng và ID phiên tăng. Trả 20 hàng và hạng của tài khoản ở mọi trang. Flutter hiển thị avatar dự phòng, đánh dấu “Bạn”, tải thêm và kéo làm mới.
- Trang chủ giữ thử thách Sudoku và danh mục theo kỹ năng, mở các bộ chọn chế độ mới. Ghi rõ tiến độ Sudoku tại thiết bị. Điều hướng chính là Trang chủ, Xếp hạng, Hồ sơ.
- Hồ sơ ở chế độ xem và dùng `/api/auth/me` cùng `GET /api/scores/me?game=&page=`. Hiện thông tin tài khoản, thống kê theo trò và lịch sử 20 ván mới nhất mỗi trang, có trạng thái thắng/hòa/thua Caro và số liệu phù hợp từng trò. Giữ tải lại hồ sơ và đăng xuất.

## Nghiệm thu

- Chạy test Node và build TypeScript. Trên MySQL thử nghiệm, nâng cấp từ schema Tuần 5, kiểm tra kích thước/mức chơi, luật nước đi, phân quyền, thử lại, nộp đồng thời, điểm sàn, Sudoku cũ, kỳ tuần/tháng, phân trang, đồng điểm và hạng ngoài trang.
- Chạy phân tích, test Flutter và build APK. Trên giả lập, hoàn thành ván Xếp hình và Caro xếp hạng, đối chiếu màn hình kết quả, lịch sử, bảng xếp hạng và MySQL. Kiểm tra lỗi kết nối khi đánh/nộp, lọc và kéo làm mới, trạng thái chưa có hạng, màn hình hẹp và hồi quy Sudoku/Luyện tập.
- Khi nghiệm thu xong, merge vào `develop` và tạo tag local `week-6`.
