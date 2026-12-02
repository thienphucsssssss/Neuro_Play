# Nghiệm thu Neuro Play · Tuần 12

## Bản dựng và thiết bị

- Mốc nền `05d6e76` (`week-11`). APK demo Flutter debug có mã `vn.edu.hutech.game_tri_tue`, phiên bản `0.1.0+1`, chạy API qua ADB reverse cổng `3011`.
- Build từ mã ứng dụng tại `44765dd` với Flutter 3.50.1, Dart 3.14.0 và Node.js 24.14.0. APK có Flutter runtime cho `x86_64` và `arm64-v8a`.
- Hai giả lập Android 16 (API 36) kiến trúc x86_64, thiết bị `emulator-5556` và `emulator-5554`. APK cài được trên cả hai. Hai tài khoản thử đăng nhập được vào Trang chủ.
- Kiểm thử điện thoại Android thật chờ thiết bị xuất hiện trong `adb devices -l`. Các ca cần chạy là cài và mở APK ARM64, lưu một ván Sudoku, quét trực tiếp đề giấy và kiểm tra khi xoay hoặc chuyển nền.

## Kết quả tự động

| Kiểm tra | Kết quả |
| --- | --- |
| `dart analyze`, `flutter test` | Sạch và 84/84 test qua. Có kiểm tra thứ tự CTA Trang chủ, danh sách trò và điểm trên màn Kết quả ở bố cục hẹp. |
| `npm.cmd run build`, `npm.cmd test` | Build TypeScript thành công, 27/27 test qua khi chạy lại sau khi hoàn tất Gradle. Lần chạy đồng thời với build APK bị timeout ở test khôi phục worker Rubik. |
| `npm.cmd run test:auth` | 20/20 test tích hợp MySQL qua, gồm xác thực, quyền phiên, điểm và phản hồi khi nước đi hoặc nộp bị lặp. |
| `npm.cmd run test:matches` | 7/7 test qua, gồm cùng đề, reconnect, kết quả và ELO cập nhật một lần. |
| `npm.cmd run test:chat` | 4/4 test qua, gồm tin theo thứ tự, lịch sử, số chưa đọc và trạng thái online. |
| `npm.cmd run db:check` | Kết nối MySQL 8.4.13 và tìm thấy bốn trò. |

## Quan sát trên giả lập

- **Trang chủ và Sudoku.** CTA thử thách mở trực tiếp Sudoku mức Vừa. AI Coach tô ô và hiển thị gợi ý tiếng Việt trên thiết bị. Ván thử lưu 76 điểm, 06:52, 12 lỗi. Ảnh màn Kết quả, API lịch sử điểm và truy vấn trực tiếp MySQL khớp cả ba giá trị. Bảng xếp hạng Sudoku mức Vừa hiển thị 76 điểm ở hạng của tài khoản thử. Sai số nhập trong lượt thử được sửa trước khi nộp.
- **Bố cục.** Sau khi cài APK cuối, giả lập mở được ván từ nút có nhãn trợ năng theo ngữ cảnh khi xoay ngang và tăng cỡ chữ hệ thống lên 145%.
- **Mất kết nối và vòng đời.** Sau khi ngắt ADB reverse tới API, AI Coach vẫn giải thích trên thiết bị và mở được số gợi ý. Đưa app xuống nền rồi mở lại vẫn thấy ván Sudoku đang chơi. Cổng ADB được thiết lập lại khi kết thúc ca thử.
- **Rubik, Xếp hình và Caro.** Mở thực hành Rubik, xin gợi ý và phát lời giải 3D đến trạng thái **Đã giải khối**. Mở bàn Xếp hình 3×3 và bàn Caro mức Dễ trên APK demo.
- **OCR.** Ca dùng ảnh đề chuẩn trên Android nhận đúng 45/47 chữ số, hai ô còn lại cần xem lại và không có chữ số sai được điền tự động. Ca Tuần 11 đã điền lại ba ô của một lượt nhận diện khác rồi đối chiếu 81/81 ô ở lời giải.
- **Thách đấu.** Hai tài khoản cùng mở một đề với cùng thời điểm bắt đầu. Ca bỏ cuộc cập nhật ELO từ 1000/1000 sang 1016/984. Giá trị API trùng bản ghi `match_results` của MySQL.
- **Chat.** Hai giả lập gửi tin theo hai chiều. Hộp thư hiển thị online, có một tin chưa đọc trước khi mở và về 0 sau khi mở. API lịch sử trả hai tin theo đúng thứ tự gửi, khớp thứ tự bản ghi MySQL.
- **LLM.** API được thử với máy chủ mô phỏng và timeout. Kết nối tới nhà cung cấp thật cần cấu hình LLM cho máy chủ.

## Lặp lại kiểm thử

Dùng dữ liệu thử và chạy theo [hướng dẫn cài APK](README.md). Các suite tích hợp chạy với schema thử nghiệm riêng. Phiên trình diễn Android dùng tài khoản mới trong schema local. [Bộ Postman](neuro-play.postman_collection.json) đã được kiểm tra theo schema 2.1 và thử năm yêu cầu đại diện, gồm `/health`, mở đề hợp lệ, sai độ khó, thiếu token và ghi nước đi sai quyền. Điền các tài khoản thử và token khi chạy.
