# Neuro Play · Kế hoạch Tuần 12

> Mẫu 1 đã được duyệt cho Trang chủ và mẫu 3 cho Kết quả. Mốc bắt đầu là `develop` và tag `week-11` tại `05d6e76`.

**Mục tiêu** — Hoàn thành bản nộp đồ án có thể cài, chạy và trình diễn lại, kèm kết quả kiểm thử, báo cáo, slide và video demo. Phạm vi bám mục 9, 11, 14 và 15 của master plan.

**Kiến trúc** — Dùng app Flutter, REST/Socket.IO và schema MySQL hiện có. Sửa lỗi tại luồng phát sinh, thêm test hồi quy cho lỗi có thể tái hiện, rồi dùng một bản build đã nghiệm thu để chụp màn hình và quay video.

## 1. Kiểm thử và sửa lỗi theo độ ưu tiên

- [x] Lưu kết quả nền của `dart analyze`, `flutter test`, `npm.cmd run build`, `npm.cmd test`, `npm.cmd run test:auth`, `npm.cmd run test:matches`, `npm.cmd run test:chat` và `npm.cmd run db:check`. Chạy các bộ tích hợp trên schema thử nghiệm riêng. Ghi commit, phiên bản công cụ, thiết bị, trạng thái và bằng chứng vào `docs/submission/qa-results.md`.
- [x] Tạo `docs/submission/neuro-play.postman_collection.json` và `neuro-play.local.postman_environment.json` với `baseUrl` mặc định dành cho máy phát triển và biến tài khoản/token để trống. Lấy hợp đồng từ router hiện tại cho `/health`, `/api/auth`, `/api/games/{sudoku,puzzle,caro,rubik}`, `/api/scores/me`, `/api/leaderboard`, `/api/matches` và `/api/chat`. Kiểm tra đường thành công, thiếu/hết hạn token, payload sai, truy cập phiên của tài khoản khác và nộp lại. Socket.IO được xác minh bằng các suite realtime và hai Android đang đăng nhập.
- [ ] Chạy các luồng dưới đây trên emulator và ít nhất một Android thật. Dùng hai Android đồng thời cho thách đấu và chat. Ghi rõ kiểu thiết bị đã dùng. Khi thiết bị thật chưa sẵn sàng, ghi riêng các ca cần chạy lại trên máy thật.
- [ ] Xử lý trước các lỗi chặn đăng nhập, chơi, lưu điểm hoặc cài bản demo. Mỗi lỗi sửa có ca tái hiện, test phù hợp và kết quả chạy lại trên bản build cuối. Chạy lại toàn bộ suite sau đợt sửa.

| Luồng | Dấu hiệu đạt |
| --- | --- |
| Tài khoản và vòng đời app | Cài mới, tạo tài khoản, đăng nhập, khôi phục phiên sau mở lại, xử lý token hết hạn và đăng xuất. Kiểm tra mất mạng rồi kết nối lại, xoay màn hình và xuống nền trong lúc đang chơi. |
| Sudoku, Xếp hình và Caro | Kiểm tra đủ mức Sudoku, đếm lỗi và lưu một kết quả duy nhất khi nộp lại. Hoàn thành Xếp hình, Caro với máy, mở kết quả và đối chiếu điểm từ MySQL với Hồ sơ và Xếp hạng. Kiểm tra UI còn phản hồi khi Caro AI tính nước. |
| Rubik 3D | Xoay, xáo, xin gợi ý một nước và phát hết lời giải. Camera cho sửa màu trước khi giải. Kiểm tra `/health` còn phản hồi trong lúc worker chạy solver. |
| Thách đấu và chat | Hai tài khoản vào cùng đề, xử lý ngắt/kết nối lại và kiểm tra ELO chỉ cập nhật một lần. Chat nhận hai chiều, tải lịch sử khi mở lại, hiển thị đúng online và số chưa đọc. Đối chiếu bản ghi MySQL bằng dữ liệu thử. |
| AI Coach và OCR | Kiểm tra gợi ý khớp ô, bước mở đáp án và gợi ý ngoại tuyến. Thử nhà cung cấp LLM thật khi có cấu hình. Dùng đề in có đáp án chuẩn trên camera thật, thử quyền bị từ chối, ảnh xoay và sửa một ô OCR chưa chắc. So kết quả với đáp án. |

## 2. Tinh chỉnh UI đã chọn

Tập trung vào Trang chủ và màn Kết quả/Hồ sơ phục vụ demo. Trang chủ hiện có thẻ **Thử thách hôm nay** và bốn trò được nhóm theo kỹ năng. Kết quả Sudoku và Hồ sơ đã có điểm và thông tin lượt chơi. Chỉ dùng dữ liệu app thực sự ghi nhận. Áp dụng `DESIGN.md` và `STYLE.md` cho khoảng cách, màu, chữ tiếng Việt, vùng chạm tối thiểu 48dp và nhãn TalkBack. Dùng bố cục tham khảo với hình minh họa và nhận diện của Neuro Play.

| Mẫu | Điểm có thể áp dụng | Tệp dự kiến kiểm tra |
| --- | --- | --- |
| **1 · Elevate** | Đặt một thử thách có hành động chính ở đầu Trang chủ, gom các trò còn lại phía dưới. | `app/lib/game_home.dart` |
| **2 · NeuroNation** | Làm rõ nhóm kỹ năng và bốn trò bằng nhãn ngắn kèm hình mô tả cơ chế chơi của từng trò. | `app/lib/game_home.dart` |
| **3 · Peak** | Đưa kết quả chính lên trước, nhóm điểm, thời gian, lỗi hoặc lịch sử bên dưới để đọc nhanh. | `app/lib/sudoku/sudoku_result.dart`, `app/lib/scores/profile_pane.dart` |

- [x] Ghi mẫu đã duyệt rồi giới hạn thay đổi Flutter trong các màn tương ứng. Xác minh vẫn mở được các trò, thách đấu, chat, Xếp hạng và Hồ sơ từ các lối hiện có.
- [x] Chạy lại widget test liên quan. Kiểm tra màn nhỏ, cỡ chữ lớn, nhãn TalkBack cho chỉ số và thao tác chính. Lấy ảnh màn hình từ bản build cuối để dùng chung cho báo cáo, slide và video.

## 3. Báo cáo và slide

- [x] Soạn `neuro-play-bao-cao.docx` và xuất PDF trong `docs/submission/`. Bám dàn ý mục 15 gồm khảo sát, phạm vi, use case, kiến trúc, thiết kế dữ liệu, giao diện, thuật toán thực tế, AI/3D, kiểm thử và tài liệu tham khảo. Dựng ERD từ `server/sql/001_initial.sql` đến `006_direct_chat.sql`, sơ đồ tuần tự đăng nhập và thách đấu từ mã hiện tại. Đối chiếu các thuật toán với mã trước khi mô tả trong báo cáo.
- [x] Soạn `neuro-play-slide.pptx`, dự kiến 10–12 slide. Trình bày mục tiêu, các luồng chính, kiến trúc, AI Coach/OCR/Rubik, kết quả kiểm thử và giới hạn đã quan sát. Dùng ảnh thật từ APK đã kiểm thử và phân biệt hành vi đã xác minh trên giả lập, máy thật hoặc dịch vụ mô phỏng.

## 4. APK, video và bàn giao

- [x] Dựng APK demo từ bản mã đã qua QA. Chạy API với schema demo sạch và tài khoản thử. Dùng APK debug cho demo HTTP nội bộ, hoặc bản ký phù hợp nếu yêu cầu nộp là bản release và đã có đầu cuối HTTPS. Kiểm tra cài mới, kết nối API, chơi và lưu điểm theo hướng dẫn trước khi đóng gói.
- [x] Quay `neuro-play-demo.mp4`, dự kiến 3–5 phút. Mở đầu bằng đăng nhập và Trang chủ, hoàn thành Sudoku rồi mở kết quả và Xếp hạng, minh họa ngắn Xếp hình/Caro, sau đó trình diễn Rubik, AI Coach và OCR. Dùng đoạn hai màn hình ngắn cho thách đấu/ELO và chat. Xem lại video xuất để kiểm tra chữ, âm thanh và việc che thông tin tài khoản.
- [x] Soạn `docs/submission/README.md` để ghi phiên bản APK, SHA-256, cách nạp MySQL, bật API và cài APK. Đặt bản sao báo cáo, slide, video và APK vào gói nộp riêng. Kiểm tra gói không có `.env`, khóa ký, token, mật khẩu hay dữ liệu người dùng thật.
- [ ] Sau khi nghiệm thu, merge nhánh Tuần 12 vào `develop` và gắn tag `week-12` tại commit đã dùng build APK. Mốc này là đề xuất bàn giao của kế hoạch.

## Nguồn mẫu giao diện

1. **Elevate** — [Ảnh mục bài tập hằng ngày](https://themindcompany.com/stay-sharp-with-puzzles.svg) · [Trang Elevate](https://themindcompany.com/apps/elevate).
2. **NeuroNation** — [Ảnh nhóm Suy luận](https://img.cdn.neuronation.com/seo_article_22.09/Brain%20Games/NeuroNation%20Brain%20Games%20-%20Reasoning.png) · [Trang Brain Games](https://www.neuronation.com/science/en/brain-games/).
3. **Peak** — [Ảnh màn thống kê](https://is1-ssl.mzstatic.com/image/thumb/Features211/v4/92/8e/ff/928eff2b-f456-36b4-f33c-318d3b8a59aa/01a382d7-d5a0-406d-874b-0811f4cbf28f.png/500x942bb-60.jpg) · [Bài giới thiệu trên App Store](https://apps.apple.com/gb/iphone/story/id1295713363).

## Giả định

- Bản nộp dành cho Android và demo đồ án. Tinh chỉnh thẻ thử thách trên Trang chủ theo mẫu 1 và thứ bậc thông tin kết quả Sudoku theo mẫu 3.
- Báo cáo `.docx`/PDF, slide `.pptx` và video `.mp4` là định dạng đề xuất, chờ áp dụng mẫu nộp của môn nếu được cung cấp.
- Tuần 11 đã kiểm tra Coach ngoại tuyến và OCR trên emulator. Ca camera Android thật và kết nối LLM thật vẫn cần thiết bị và cấu hình để nghiệm thu riêng.

## Tình trạng nghiệm thu Tuần 12

- APK debug x64/ARM64, báo cáo Word/PDF, slide PowerPoint, video MP4 và hướng dẫn đã có trong gói nộp local. Bộ source có tài liệu và request Postman. [Kết quả kiểm thử](submission/qa-results.md) · [Hướng dẫn demo](submission/README.md)
- Hai giả lập đã chạy các ca chính. Ván Sudoku và ELO đã được đối chiếu với MySQL. Bộ test qua gồm 84 Flutter, 27 Node.js và 31 tích hợp MySQL.
- Điện thoại Android thật chưa xuất hiện trong ADB. Ca nghiệm thu trên máy thật và bước merge/tag `week-12` còn chờ kết nối thiết bị.
