# Neuro Play · Kế hoạch Tuần 11

**Mục tiêu** — Giải thích gợi ý Sudoku bằng tiếng Việt và nhập đề Sudoku 9×9 từ ảnh chụp theo mục 8 và 9 của master plan. Mốc triển khai là `develop` và tag `week-10` tại `ad2e088`.

**Kiến trúc đề xuất** — Flutter tính các bước suy luận và xử lý ảnh trên Android. Node.js diễn giải bước đã kiểm tra thông qua LLM, có gợi ý tiếng Việt dự phòng. Bộ giải đề chụp chạy trên thiết bị và tách khỏi phiên chơi tính điểm.

**Giao diện đã chốt** — Mẫu 1 cho AI Coach, với phần giải thích bên dưới bàn. Mẫu 3 cho camera, với khung căn 9×9 và nút chụp ở giữa.

## Phạm vi và hướng giao diện

- **AI Coach** nằm trong bàn Sudoku chơi đơn, tại vị trí gợi ý hiện có. Người chơi thấy ô cần chú ý và lý do loại trừ. Khi có bước chắc chắn, dùng **Xem số** để lộ đáp án cho ô đó. Người chơi vẫn tự nhập qua bàn phím Sudoku. Đề xuất ưu tiên phần giải thích dưới lưới để người chơi nhìn được ví dụ trong lúc đọc.
- **Quét đề Sudoku** nằm trong màn Sudoku, cạnh các lựa chọn chơi. Người chơi chụp qua khung căn 9×9 hoặc chọn ảnh có sẵn, chỉnh vùng cắt nếu cần rồi đối chiếu lưới 81 ô. Hỗ trợ **Chụp lại**, **Xóa ô** và **Nhập tay**. Sau khi xác nhận, có thể **Xem lời giải** cho đề hợp lệ có nghiệm duy nhất.
- Dùng theme Neuro Play, nút tối thiểu 48dp và nhãn TalkBack cho mục tiêu gợi ý, ô nghi đọc sai và lỗi trùng số. Dấu và nhãn giúp phân biệt tình trạng ô ngay cả khi không phân biệt được màu. [DESIGN.md](../DESIGN.md) · [STYLE.md](../STYLE.md)
- Giới hạn OCR bản đầu ở đề in chữ số 1–9 với lưới 9×9, chụp gần vuông góc và đủ sáng. Rubik đã có camera và xác nhận màu từng mặt. Chat, điểm chơi đơn, đề hằng ngày và ELO tiếp tục dùng các luồng hiện tại. [Tài liệu quét Rubik](rubik-scan-solve.md)

## Hạng mục 1 · AI Coach cho Sudoku chơi đơn

**Tệp dự kiến** — Thêm `app/lib/sudoku/sudoku_coach.dart`, `app/test/sudoku_coach_test.dart`, `server/src/sudoku/coach.ts` và `server/test/sudoku-coach.test.mjs`. Tích hợp vào `sudoku_screen.dart`, `sudoku_board.dart`, `api_client.dart` và router Sudoku. Tận dụng `SudokuBoard.candidatesAt`, lưới và cách làm nổi ô hiện có.

- [x] Kiểm thử bộ suy luận với ô chỉ còn một số, số chỉ xuất hiện ở một vị trí trong hàng/cột/khối, bàn có lỗi và bàn chưa có bước chắc chắn. Khi có xung đột, ưu tiên chỉ vị trí cần rà soát. Khi chưa có bước chắc chắn, chỉ hướng rà soát ứng viên.
- [x] Định nghĩa `SudokuHint` với `technique`, `targetCell`, `candidates`, `evidenceCells` và `boardRevision`. Phần nội dung xác định bằng luật trên thiết bị chạy được ngoại tuyến. Dùng cùng một kết quả có cấu trúc để tô lưới và dựng lời giải thích dự phòng.
- [x] Thêm `POST /api/games/sudoku/coach` nhận `sessionId`, `moveNo` và ngữ cảnh của bước gợi ý. Server xác thực phiên JWT, kiểm tra quyền sở hữu và đối chiếu bàn đã lưu. Máy chủ giữ khóa API, cache theo trạng thái bàn và loại gợi ý, giới hạn 10 lượt/phút/tài khoản và dừng chờ LLM sau 5 giây.
- [x] Bộ luật xác định vị trí ô, số điền và căn cứ của gợi ý. Sau khi kiểm tra bước, máy chủ gửi tên kỹ thuật và hai cách giải thích tiếng Việt đã duyệt để LLM chọn. Phản hồi chỉ được dùng khi có chỉ số hợp lệ. Nếu dịch vụ chưa cấu hình, quá thời gian hoặc mất mạng, ứng dụng giữ giải thích trên thiết bị. Khi bàn đã đổi, ứng dụng bỏ phản hồi theo revision cũ.
- [x] Chạy `npm.cmd run build`, `npm.cmd test` và bộ test Flutter. Kiểm tra giao tiếp với dịch vụ LLM bằng máy chủ HTTP mô phỏng, bao gồm phản hồi hợp lệ và timeout. Kiểm tra vượt giới hạn và truy cập phiên của người khác bằng bộ kiểm thử tích hợp MySQL.

## Hạng mục 2 · Quét, rà soát và giải đề Sudoku

**Tệp dự kiến** — Thêm `app/lib/sudoku/scan/sudoku_scan_screen.dart`, `sudoku_scan_review.dart`, `sudoku_ocr.dart`, `app/lib/sudoku/sudoku_solver.dart` và bộ test trong `app/test/sudoku_scan/`. Dùng lại thư viện `camera`, mẫu quản lý vòng đời và quyền Android ở màn quét Rubik, cùng lưới và bàn phím Sudoku.

- [x] Dùng ảnh đề in có sẵn với đáp án chuẩn để thử ML Kit Text Recognition trên thiết bị. Chuẩn hóa hướng ảnh, cắt theo khung 9×9 và gán ký tự nhận được về ô theo vị trí. Nếu có nhiều ký tự trong một ô, ký tự không phải 1–9 hoặc vùng có dấu mực nhưng thiếu chữ số đáng tin cậy, giữ ô ở trạng thái cần kiểm tra. Google khuyến nghị đủ độ nét và kích thước ký tự khoảng 16 × 16 px trở lên. [ML Kit Text Recognition trên Android](https://developers.google.com/ml-kit/vision/text-recognition/v2/android#input-image-guidelines)
- [x] Chuẩn hóa đầu ra OCR thành 81 ô gồm chữ số hoặc trạng thái trống, kèm các ô cần rà soát. Mọi đề quét đi qua màn xác nhận. Cho sửa số hoặc xóa ô với bàn phím Sudoku. Xử lý từ chối quyền, camera giả lập không khả dụng, ảnh mờ và số nhận sai bằng luồng chụp lại hoặc nhập tay. Xóa ảnh tạm sau khi xử lý hoặc khi hủy. Ảnh không rời thiết bị.
- [x] Bộ giải Flutter kiểm tra trùng hàng/cột/khối rồi đếm đến tối đa hai nghiệm với giới hạn công việc. Hiển thị rõ đề mâu thuẫn, không có nghiệm hoặc có nhiều nghiệm. Chỉ hiển thị lời giải khi xác nhận duy nhất một nghiệm. Số điền bằng bộ giải phải nhìn khác số đề đã xác nhận. Luồng này không tạo phiên điểm, ELO hay thành tích hằng ngày.
- [x] Kiểm tra bằng ảnh đề có đáp án chuẩn trên một giả lập Android, gồm ảnh xoay, ô mơ hồ và sửa ô trước khi giải. Dùng test Dart kiểm tra đề có nhiều nghiệm, xung đột và giới hạn công việc. Chạy `dart analyze`, bộ test Flutter và build APK.

## Nghiệm thu và bàn giao

- [x] Trên Android, kích hoạt AI Coach trong ván chơi đơn, đối chiếu ô và giải thích. Ngắt cổng chuyển tiếp tới API rồi kiểm tra lại bản dự phòng. Mở ảnh đề in, sửa các ô được đánh dấu và đối chiếu lời giải. Dùng test tích hợp MySQL kiểm tra nộp ván và lưu điểm theo luồng hiện có.
- [x] Mở Tin nhắn và Bảng xếp hạng trên Android. Mở camera Rubik và chụp một mặt để đến bước xem lại màu. Chạy lại test tích hợp Thách đấu, điểm Sudoku, ELO, chat và bảng xếp hạng. Đường mở AI Coach và OCR nằm ở luồng Sudoku chơi đơn.
- [x] Ghi lựa chọn giao diện, tạo nhánh `codex/week-11-ai-coach-sudoku-ocr` từ `ad2e088` và commit kế hoạch trước khi viết mã.

### Kết quả kiểm thử

- Giả lập Android 16 (API 36) mở được camera Sudoku, chụp, chuyển sang màn căn lưới và mở lại camera khi chọn **Chụp lại**.
- Với đề thử có 47 chữ số, ảnh gốc đọc đúng 44 số và đánh dấu 3 ô. Sau khi người dùng điền lại ba ô, lời giải khớp 81/81 ô. Với ảnh xoay 90° rồi xoay lại trong app, OCR đọc đúng 45 số và đánh dấu 2 ô. Cả hai lượt đều không có chữ số sai được điền tự động.
- `dart analyze` sạch, 84 test Flutter và 27 test Node.js đều qua. Các bộ tích hợp xác thực và điểm số (20), thách đấu (7) và chat (4) đều qua với MySQL. APK debug `android-x64` build thành công.
- Phạm vi nghiệm thu là một giả lập. Thử OCR bằng camera điện thoại thật và gọi nhà cung cấp LLM thật còn chờ thiết bị và cấu hình tương ứng.

## Ảnh tham khảo để chốt trước khi code

1. **Sudoku 10’000** — Khung giải thích dưới lưới và các ô liên quan vẫn hiện đầy đủ. Đây là hướng đề xuất cho AI Coach. [Ảnh mẫu](https://1gravity.com/images/play_screen_hint_1_1613494460665_framed.png) · [1gravity](https://1gravity.com/)
2. **Open Sudoku** — Hộp thoại hướng dẫn từng bước trên bàn chơi. Phù hợp khi muốn mở phần giải thích chi tiết theo yêu cầu. [Ảnh mẫu](https://f-droid.org/repo/org.moire.opensudoku/en-US/phoneScreenshots/9_en-US.png) · [F-Droid](https://f-droid.org/packages/org.moire.opensudoku/)
3. **SudokuScan** — Khung 9×9 rõ trên camera và nút chụp ở giữa. Đây là hướng đề xuất cho màn camera trước bước sửa và xác nhận. [Ảnh mẫu](https://www.sudokuscan.app/assets/img/mobile-app/app.png) · [SudokuScan](https://www.sudokuscan.app/)
