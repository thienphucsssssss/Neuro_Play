# API giải khối lập phương 3×3

## `POST /api/games/rubik/solve`

Gửi `Authorization: Bearer <accessToken>` và `Content-Type: application/json`. Máy chủ nhận đúng một trường `facelets` và dùng luồng phiên đăng nhập hiện có. Máy chủ nhận ký hiệu màu của 54 ô, mỗi mặt đọc từ trái sang phải và từ trên xuống dưới, theo thứ tự `U R F D L B`. Mỗi ký hiệu xuất hiện đúng chín lần và tâm mỗi mặt khớp với ký hiệu mặt. Flutter dùng cùng hợp đồng này để giải khối đã nhập màu hoặc xin gợi ý cho thế khối đang luyện tập.

```json
{"facelets":"UUUUUUUUURRRRRRRRRFFFFFFFFFDDDDDDDDDLLLLLLLLLBBBBBBBBB"}
```

Phản hồi `200` cho khối đã giải là `{"moves":[],"moveCount":0}`. Với khối đang xáo trộn, `moves` chứa các nước theo chuẩn `R`, `U'`, `F2` và `moveCount` bằng độ dài mảng. Header `Server-Timing` ghi số mili giây worker xử lý, gồm kiểm tra cấu trúc và tìm lời giải.

| HTTP | `code` | Ý nghĩa |
| --- | --- | --- |
| 400 | `INVALID_COLORS` | Sai định dạng, số ô, số lượng từng màu hoặc tâm |
| 400 | `UNSOLVABLE_STATE` | Các cạnh, góc hoặc hoán vị không thể có trên khối thật |
| 401 | Theo API xác thực | Thiếu token hoặc phiên đăng nhập đã hết hạn |
| 413 | `INVALID_COLORS` | JSON vượt 1 KiB |
| 415 | `INVALID_COLORS` | JSON có kiểu mã hóa máy chủ không hỗ trợ |
| 429 | `RATE_LIMIT` | Quá 10 lần gửi mỗi phút trên cùng tài khoản |
| 503 | `SOLVER_BUSY` hoặc `SOLVER_UNAVAILABLE` | Hàng đợi đầy hoặc worker chưa phục vụ được |
| 504 | `SOLVER_TIMEOUT` | Hết 10 giây tính từ khi yêu cầu được nhận vào hàng đợi |
| 500 | `SOLVER_UNAVAILABLE` | Lỗi xử lý ngoài dự kiến |

Lỗi có trường `error` bằng tiếng Việt. Worker nạp bảng tra hai pha lúc máy chủ khởi động và xử lý từng khối. Nếu phải dừng worker do quá thời gian, lượt thử sau khởi tạo worker thay thế. Ảnh camera được xử lý trên thiết bị. [Kiến trúc và hướng quét](rubik-scan-solve.md)

## Ván Rubik 3×3 Xếp hạng

Các route có tiền tố `/api/games/rubik/ranked` và yêu cầu JWT. Cài migration `009_rubik_ranked.sql` trước khi bật API.

| Method | Route | Nội dung |
| --- | --- | --- |
| POST | `/new` | Tạo ván từ 20 nước xáo trộn của máy chủ. Trả 201 và trạng thái đầu. |
| GET | `/:sessionId` | Đọc lại trạng thái cùng kết quả đã lưu của chủ phiên. |
| POST | `/:sessionId/move` | Gửi `{"moveNo":1,"move":"R"}`. Nước mới phải là số thứ tự kế tiếp. |
| POST | `/:sessionId/hint` | Gửi `{"moveNo":0}` trên đúng phiên bản đang hiển thị. Trả thêm `hintMove` trong cùng snapshot. |

Snapshot gồm `sessionId`, `facelets`, `moveNo`, `hintsUsed`, `hintMove`, `startedAt`, `serverNow` và `result`. `hintMove` gắn với `moveNo` hiện tại và được xóa khi chấp nhận nước mới. Yêu cầu gợi ý lại cho cùng thế khối trả cùng một nước và tính một lần. Điểm trừ chỉ áp dụng cho gợi ý được cấp trong phiên xếp hạng qua endpoint này.

Khi máy chủ xác nhận nước cuối và khối đã giải, `result` trả `score`, `durationSec`, `moveCount` và `hintsUsed`. MySQL lưu kết quả cùng giao dịch với nước cuối. Điểm là `max(0, 1000 - durationSec - 5 × moveCount - 40 × hintsUsed)`. Nộp lại nước cuối cùng nội dung trả kết quả đã lưu. Ván khác chủ trả 404 và nước sai thứ tự trả 409 để app đọc lại phiên.

Đọc bảng bằng `GET /api/leaderboard?game=rubik&difficulty=medium&period=week` và lịch sử bằng `GET /api/scores/me?game=rubik`. Màn hình hiển thị mức `medium` của Rubik dưới nhãn 3×3. Postman có ví dụ mở ván, đọc lại phiên, xin gợi ý, gửi nước và đọc bảng điểm.
