# Plan con Biến động hạng theo tuần

## Mục tiêu

Hiển thị biến động hạng bằng ký hiệu **↑2** và **↓1** dựa trên mốc đầu tuần trong đúng bảng đang xem.

## Kiến trúc

API đối chiếu vị trí hiện tại với vị trí tính bằng kết quả đã có ở đầu tuần. Chốt tuần vào 00:00 thứ Hai theo giờ Việt Nam. Với bảng tuần, mốc so sánh là hạng khi kết thúc tuần trước trong cùng trò, độ khó và tiêu chí. Tab Bạn bè nếu đã triển khai cần ghi lại tập bạn bè tại mốc so sánh hoặc bỏ chỉ báo khi không thể so sánh cùng tập.

## Công việc

- [x] Viết test cho người lên hạng, tụt hạng, giữ nguyên, người mới có hạng và đồng hạng ở hai phía mốc. Kiểm tra mốc Chủ nhật sang thứ Hai trong UTC+7.
- [x] Thêm kết quả hạng trước đó và độ dịch chuyển vào API. Tính cho các dòng trả về và người dùng hiện tại với cùng quy tắc, giới hạn truy vấn theo bảng đang xem. Với kỳ không so sánh hoặc thiếu hạng trước đó, trả giá trị rỗng. Đo truy vấn trên dữ liệu đủ lớn trước khi quyết định lưu ảnh chụp thứ hạng.
- [x] Hiển thị **↑n** khi tăng và **↓n** khi giảm, có nhãn trợ năng đầy đủ. Giữ chỗ hiển thị ổn định khi vắng biến động. Kiểm tra khi đổi bộ lọc giữa lúc tải và sau khi tuần kết thúc.
- [x] Đối chiếu số hạng trước và sau từ MySQL với app trên Android. Kiểm tra nhãn “Tăng 2 hạng” và “Giảm 1 hạng” trong cây trợ năng Android và widget test.

## Tiêu chí hoàn thành

Mọi mũi tên có mốc so sánh xác định, cùng luật xếp hạng và cùng phạm vi. Ký hiệu trên UI dùng mũi tên **↑ / ↓**.

## Kết quả kiểm thử

- 106 bài Flutter và 31 bài tích hợp MySQL đạt. Kiểm tra đổi kỳ, đổi phạm vi, tự tải lại khi hết tuần và chuyển tiếp đồng hạng.
- Hai bộ kết quả MySQL được đối chiếu độc lập với dữ liệu hiển thị trên giả lập. Hạng 4 lên hạng 2 hiển thị **↑2**, hạng 1 xuống hạng 2 hiển thị **↓1**.
- Truy vấn bảng tuần trên MySQL thử nghiệm với 600 người chơi và 2.400 kết quả có trung vị 17,6 ms trong 9 lần đo cục bộ. Hạng tuần trước được tính từ kết quả hiện có.