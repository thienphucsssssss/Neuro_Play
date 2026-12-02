# Quét và giải khối lập phương 3×3

Trong **Trang chủ → Suy luận logic → Khối lập phương 3D**, chọn **Quét bằng camera** hoặc **Nhập màu bằng tay**. Rà soát các ô đã đánh dấu, sửa số ô theo màu rồi bấm **Giải**. Dùng **Lùi**, **Tự chạy**, **Tạm dừng** và **Tiếp** để thực hiện từng bước trên khối thật. Hướng xoay luôn được đọc khi nhìn thẳng vào mặt được nêu.

## Luyện tập 3×3

- Chọn **Luyện tập 3×3** để mở một thế tạo từ 20 nước xáo trộn hợp lệ. Kéo quanh tâm mặt để xoay lớp đang nhìn, kéo nền để đổi góc nhìn. Chọn `U R F D L B` và dùng **Xoay thuận**, **Xoay ngược** hoặc **Xoay 180°** để điều khiển một mặt bất kỳ.
- **Hoàn tác** lùi một nước. **Về thế ban đầu** quay lại đề đang luyện. **Xáo trộn mới** tạo lại đề và số nước về 0. **Tải lại khối 3D** đồng bộ với thế và số nước Flutter đã xác nhận.
- **Gợi ý nước tiếp theo** gửi thế hiện tại đến API. **Áp dụng nước này** xoay đúng một nước. Nếu đi theo gợi ý, app dùng phần lời giải đã tải để hiện nước tiếp theo, kể cả khi mất mạng. Khi đổi thế theo cách khác, app lấy gợi ý mới cho thế đó.
- **Xem lời giải** phát từ thế đang luyện. Khi quay lại, bạn tiếp tục tại cùng thế và số nước. Nếu kết nối lỗi khi xin gợi ý, có thể xoay khối cục bộ hoặc bấm **Thử lại gợi ý**.

## Kiến trúc

```text
Camera Android ── JPEG tạm ── Dart isolate ── 9 mẫu RGB mỗi mặt
                                                    │
                                        6 tâm làm chuẩn CIELAB
                                                    │
Nhập tay ──────────────────────────────► Xác nhận / sửa 54 ô
                                                    │
                                       Dio + phiên JWT hiện có
                                                    │
Express ── kiểm tra màu, xác thực, giới hạn ──► worker Kociemba
   ▲                                                │
   └───────────── chuỗi nước / lỗi cấu trúc ────────┘
                         │
                Dart CubeState + lịch trình
                         │ JSON
                WebView + Three.js cục bộ
                         │ xác nhận bước + 54 ô đã hiển thị
                         └─────────────────────────► Flutter
```

Camera lấy trung bình một vùng nhỏ ở tâm mỗi ô trong lưới 3×3. Image isolate giải mã JPEG, áp dụng hướng EXIF rồi lấy mẫu trong vùng vuông giữa ảnh, cùng tỷ lệ với preview. Ảnh được xóa sau khi đọc. Sau mỗi lần chụp, app hiện chín màu đọc được và báo nếu tâm gần màu một mặt đã lưu. **Dùng mặt này** mới lưu mẫu và chuyển sang mặt kế tiếp. **Chụp lại mặt này** bỏ lần chụp vừa rồi. Màn xác nhận cuối giữ mẫu RGB trong bộ nhớ để chụp lại từng mặt. API nhận chuỗi ký hiệu màu.

App dùng khoảng cách CIEDE2000 trong không gian CIELAB để chọn màu tâm gần nhất. Hệ số tin cậy là chênh lệch hai khoảng cách gần nhất chia cho khoảng cách đứng thứ hai. Ngưỡng cảnh báo tâm gần nhau là ΔE00 dưới 10, một giá trị ban đầu để kiểm tra trên thiết bị thật. Dữ liệu tổng hợp trong test đạt 54/54 ô ở ánh sáng chuẩn, khi thêm nhiễu và khi giảm độ sáng còn 55% kèm lệch màu nhẹ. Công thức và các giá trị kiểm thử được đối chiếu với dữ liệu công bố của Sharma, Wu và Dalal. [Tài liệu CIEDE2000](https://hajim.rochester.edu/ece/sites/gsharma/ciede2000/)

Worker dùng `@turnwise/cube-solver` 1.0.1 với bảng tra khởi tạo khi máy chủ chạy và kiểm tra cấu trúc mảnh. Phiên bản này có API `prepare()` và lỗi kiểu dữ liệu riêng cho góc xoắn, cạnh lật và chẵn lẻ. Bộ giải trên npm `cubejs` đã lâu chưa có bản phát hành. Flutter áp dụng thử toàn bộ lời giải bằng mô hình Dart trước khi mở 3D. WebView đối chiếu màu sau phép xoay với trạng thái Dart rồi mới xác nhận bước. [API giải khối](api-rubik.md), [Turnwise cube solver](https://www.npmjs.com/package/@turnwise/cube-solver)

## Hướng cầm và thứ tự 54 ô

Quy ước mặc định của giao diện là tâm trắng ở trên, tâm xanh lá phía trước, tâm đỏ ở bên phải. Xác định mặt bằng **màu tâm**. Với từng ảnh, đưa mặt cần chụp thẳng về camera và dùng hai cạnh được nêu trong bảng để giữ đúng hướng. Đọc mỗi mặt từ trái sang phải, trên xuống dưới, với sơ đồ trải sau.

```text
              ┌──────────┐
              │ U1 U2 U3 │   U: cạnh trên giáp B
              │ U4 U5 U6 │
              │ U7 U8 U9 │
   ┌──────────┼──────────┼──────────┬──────────┐
   │    L     │    F     │    R     │    B     │   Các mặt ngang: cạnh trên giáp U
   └──────────┼──────────┼──────────┴──────────┘
              │    D     │   D: cạnh trên giáp F
              └──────────┘
```

| Lượt | Mặt và tâm | Cạnh trên giáp | Cạnh phải giáp | Vị trí chuỗi |
| --- | --- | --- | --- | --- |
| 1 | U · Trắng | B · Xanh dương | R · Đỏ | 1–9 |
| 2 | R · Đỏ | U · Trắng | B · Xanh dương | 10–18 |
| 3 | F · Xanh lá | U · Trắng | R · Đỏ | 19–27 |
| 4 | D · Vàng | F · Xanh lá | R · Đỏ | 28–36 |
| 5 | L · Cam | U · Trắng | F · Xanh lá | 37–45 |
| 6 | B · Xanh dương | U · Trắng | L · Cam | 46–54 |

Mỗi ký tự mô tả tâm có cùng màu với ô đó. Ví dụ `F2` trong danh sách lời giải là xoay mặt trước 180°. Ô thứ hai trên mặt trước trong chuỗi là ô ở vị trí 20, có thể chứa bất kỳ ký tự màu nào. Khối đã giải được mã hóa như sau.

```text
UUUUUUUUURRRRRRRRRFFFFFFFFFDDDDDDDDDLLLLLLLLLBBBBBBBBB
```

## Checklist kiểm thử thủ công

| Tình huống | Kết quả cần thấy |
| --- | --- |
| Ánh sáng ban ngày dịu, đèn vàng, ánh sáng yếu | Lưới khớp chín ô, có thể sửa ô nghi ngờ hoặc chụp lại mặt cụ thể |
| Khối nhựa màu liền và khối dán tem | Hướng theo màu tâm, đủ 54 mẫu và sáu bộ đếm `9/9` sau khi xác nhận |
| Một góc bị xoắn, một cạnh bị lật | Máy chủ báo lỗi tiếng Việt, màn sửa giữ nguyên 54 ô |
| Từ chối quyền, từ chối vĩnh viễn, hoặc thiết bị thiếu camera sau | Có đường quay lại nhập tay. Quyền bị chặn có đường mở Cài đặt |
| Máy chủ mất kết nối hoặc trả quá thời gian | Giữ dữ liệu nhập và hiện nút thử giải lại |
| Phát lời giải, tạm dừng, lùi, đổi tốc độ và tải lại WebView | Bước hiển thị khớp màu khối. Sau bước cuối thấy **Đã giải khối** |
| Mất mạng sau khi đã nhận lời giải | Màn 3D tiếp tục phát từ tài nguyên trong APK |

## Tham khảo luồng quét

| Repo | Ý tưởng đối chiếu với Neuro Play |
| --- | --- |
| [rhcpfan/ios-rubik-solver](https://github.com/rhcpfan/ios-rubik-solver) (MIT) | Xác nhận kết quả nhận diện hoặc chụp lại ngay. Neuro Play áp dụng cho từng mặt và hiển thị chín màu lấy mẫu. |
| [Convicted202/Rubikus](https://github.com/Convicted202/Rubikus) (MIT) | So màu bằng CIEDE2000. Neuro Play tự cài đặt công thức từ tài liệu công bố. |
| [redahamdouch/Rubiks_solver](https://github.com/redahamdouch/Rubiks_solver) | Dùng thứ tự chụp cố định và màu tâm để định hướng, cùng quy trình sáu mặt đang có. |
| [yihjian/AndroidRubikSolver](https://github.com/yihjian/AndroidRubikSolver) (GPL-3.0) | Đối chiếu luồng ảnh → bảng màu → hoạt ảnh lời giải. |
| [ucchiee/AndroidRubikCubeSolver](https://github.com/ucchiee/AndroidRubikCubeSolver) (GPL-3.0) | Tham khảo cách dự án Android dùng CameraX cho khâu chụp. |
| [biantsh/CubeNet](https://github.com/biantsh/CubeNet) | Nhận dạng theo LAB kết hợp mô hình dò vật thể, phù hợp để tham khảo khi nghiên cứu nhận diện tự động. |
| [brinesoftwares/Flutter-AI-Rubik-cube-Solver](https://github.com/brinesoftwares/Flutter-AI-Rubik-cube-Solver) | Đối chiếu kiến trúc tách Flutter và xử lý giải khối qua máy chủ Python. |

## Phiên bản và giới hạn

- Android là nền tảng nghiệm thu. Camera sau và WebView có WebGL 2 phục vụ hai màn tương ứng. Nhập màu bằng tay cần sáu màu theo quy ước đã ghi ở trên. Độ tin cậy quét phụ thuộc góc cầm, phản sáng và ánh sáng trên sáu mặt. Hai ô bị hoán đổi có thể giữ nguyên tổng mỗi màu, nên máy chủ tiếp tục kiểm tra cấu trúc ở bước giải.
- Trạng thái quét và chỉnh sửa nằm trong phiên màn chơi. App tự làm mới access token qua luồng đăng nhập hiện có. Nếu cả phiên hết hạn và app quay về đăng nhập, người chơi bắt đầu lần quét mới sau khi đăng nhập lại.
- Flutter ghim `camera` 0.12.2, `image` 4.13.1, `permission_handler` 13.0.2 và `webview_flutter` 4.14.1. Máy build cần Android SDK Platform 37 để biên dịch plugin quyền camera. Three.js 0.187.0 được đóng gói cùng giấy phép. Tạo lại asset bằng `npm ci` rồi `npm run build` trong `app/rubik_viewer`. APK dùng trực tiếp bản đã đóng gói. [camera](https://pub.dev/packages/camera), [image](https://pub.dev/packages/image), [permission_handler](https://pub.dev/packages/permission_handler), [webview_flutter](https://pub.dev/packages/webview_flutter), [Three.js](https://www.npmjs.com/package/three)
- Chế độ học từng tầng có thể dùng một bộ giải riêng và xác nhận từng mốc trung gian trên mô hình Dart. Chuỗi Kociemba hiện tại phù hợp với việc giải khối theo từng nước nhưng không phân loại chính xác thành các mốc học như dấu thập và tầng đầu.

## Đo hiệu năng

Năm lần gọi xác thực vào máy chủ Node.js 24 trên máy phát triển sau khi worker đã khởi tạo. Thời gian worker lấy từ `Server-Timing`, thời gian HTTP gồm toàn bộ chuyến đi từ client Node trên cùng máy.

| Lượt | Worker (ms) | HTTP (ms) | Số nước |
| --- | ---: | ---: | ---: |
| 1 | 167,41 | 174,06 | 20 |
| 2 | 150,52 | 155,57 | 19 |
| 3 | 143,89 | 148,20 | 20 |
| 4 | 191,41 | 195,42 | 12 |
| 5 | 303,88 | 308,11 | 21 |

Năm ảnh đầu tiên từ camera sau của Android Emulator API 36, chạy bản debug. Đo từ lúc gửi ảnh JPEG đã đọc vào `compute()` đến khi nhận chín mẫu. Số đo gồm giải mã, chỉnh hướng và tính trung bình ô, không gồm thời gian chụp ảnh.

| Lượt chụp | Lấy mẫu (ms) | Số ô |
| --- | ---: | ---: |
| 1 | 387,54 | 9 |
| 2 | 50,47 | 9 |
| 3 | 54,70 | 9 |
| 4 | 13,66 | 9 |
| 5 | 11,26 | 9 |

Camera giả lập đã chụp đủ sáu mặt và chụp lại mặt đầu, dùng cảnh ảo để xác nhận luồng camera và việc lưu 54 mẫu trong bộ nhớ. Với bước xem lại từng mặt, giả lập đã xác nhận việc bỏ ảnh giữ nguyên tiến độ, chụp lặp hiện cảnh báo màu tâm và xác nhận đủ sáu mặt mở màn sửa màu. Kiểm thử độ chính xác bằng khối thật dưới các điều kiện trong checklist vẫn cần thực hiện trên điện thoại.

Trên cùng giả lập, nhập tay một khối xáo trộn, gửi 54 ô đến API đã xác thực và nhận lời giải 20 nước. **Tiếp** chuyển từ bước 0 sang 1 và **Lùi** phục hồi bước 0. Sau khi tạm dừng ở bước 4, bật chế độ máy bay và tiếp tục phát. Màn 3D tới bước 20/20, trả đúng chuỗi 54 ô đã giải ở trên. Cả năm lời giải từ phép đo máy chủ cũng được áp dụng lại và kiểm tra bằng mô hình Dart.

## Nghiệm thu Tuần 8

- Trên Android Emulator API 36, từ Trang chủ đã mở Luyện tập 3×3, kéo xoay mặt trước và dùng nút xoay 180° mặt khuất. Hoàn tác, về thế ban đầu, xáo trộn mới, xoay góc nhìn và tải lại WebView đều cho đúng thế khối và số nước.
- Ngắt mạng trước khi xin gợi ý làm app hiện nút thử lại. Sau khi kết nối và nhận lời giải, đã áp dụng đúng một nước trong chế độ máy bay. Màn luyện tập hiện nước kế tiếp từ chuỗi đã lưu. Trình phát đã nghiệm thu Tiếp, Lùi, Tạm dừng ở 0,50× và Tự chạy đến 19/19 ở 1,50×. WebView trả đủ chuỗi 54 ô đã giải. Quay lại vẫn ở nước thứ hai với gợi ý đã lưu.
- Xoay màn hình và chuyển app xuống nền rồi mở lại giữ đúng thế khối, số nước và gợi ý. Đã áp dụng thêm một nước với chế độ giảm chuyển động của Android và kiểm tra TalkBack đưa tiêu điểm vào bộ đếm nước.
- `dart analyze`, 71 test Flutter, build TypeScript, 23 test Node.js và 19 test tích hợp JWT/MySQL đều đạt. Test bộ giải xác nhận job đang xử lý bị treo trả `504`, worker đó dừng, và worker thay thế trả lời giải hợp lệ cho lần gọi tiếp theo.
