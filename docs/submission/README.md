# Chạy bản demo Neuro Play

Gói gồm APK Android, báo cáo, slide và video demo. Mã nguồn, migration và các bộ kiểm thử nằm trong repo Neuro_Play. Dùng dữ liệu thử khi trình diễn.

## Khởi động API và MySQL

1. Cài Node.js 24, MySQL 8.4 và Android SDK Platform Tools. Xem thiết lập ở [README dự án](../../README.md).
2. Tạo schema MySQL dành cho demo và nạp lần lượt `server/sql/001_initial.sql` đến `006_direct_chat.sql` bằng tài khoản quản trị. Cấu hình `server/.env` từ `server/.env.example`, dùng tên schema demo, tài khoản ứng dụng và hai khóa JWT khác nhau.
3. Mở PowerShell tại `server/`. Chạy `npm.cmd ci`, `npm.cmd run db:check` và các lệnh sau.

```powershell
$env:PORT = '3011'
npm.cmd run dev
```

4. Mở PowerShell khác và chạy `Invoke-RestMethod http://127.0.0.1:3011/health`. Kết quả phải có `status` bằng `ok`.

## APK Android

APK debug dùng URL `http://127.0.0.1:3011` thông qua `adb reverse`. Bản này phục vụ demo local qua USB hoặc giả lập. Chạy các lệnh sau trong thư mục chứa APK, thay `<serial>` bằng mã thiết bị xuất hiện trong `adb devices -l`.

```powershell
adb devices -l
adb -s <serial> reverse tcp:3011 tcp:3011
adb -s <serial> install -r neuro-play-demo.apk
```

Mở **Neuro Play**, tạo tài khoản thử, chọn Sudoku, hoàn thành ván và mở **Xếp hạng** hoặc **Hồ sơ**. Cần hai tài khoản đăng nhập riêng khi demo thách đấu và chat. Với OCR, dùng ảnh đề in 9×9 đủ sáng và kiểm tra các ô có dấu hỏi trước khi xem lời giải.

Bản dựng có mã ứng dụng `vn.edu.hutech.game_tri_tue`. Kiểm tra SHA-256 với `Get-FileHash -Algorithm SHA256 .\neuro-play-demo.apk` và đối chiếu `SHA256SUMS.txt` trong gói nộp.

## Kiểm thử và trình diễn

- [Kết quả và phạm vi kiểm thử](qa-results.md)
- [Postman collection](neuro-play.postman_collection.json) và [environment mẫu](neuro-play.local.postman_environment.json). Nhập hai tài khoản thử vào environment rồi gửi từng yêu cầu theo thứ tự của luồng. Chạy `test:matches` và `test:chat` ở `server/` để thử Socket.IO.
- Mở `neuro-play-bao-cao.pdf` để đọc báo cáo, `neuro-play-slide.pptx` để trình bày và `neuro-play-demo.mp4` để xem demo.
