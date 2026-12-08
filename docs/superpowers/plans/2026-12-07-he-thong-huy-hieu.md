# Kế hoạch triển khai hệ thống huy hiệu Neuro Play

> Triển khai theo workflow [Superpowers subagent-driven development](https://github.com/obra/superpowers/blob/main/skills/subagent-driven-development/SKILL.md). Dùng các ô bên dưới theo dõi công việc sau khi duyệt plan.

**Mục tiêu** · Đưa 40 huy hiệu thuộc 7 nhóm vào Neuro Play, mỗi huy hiệu có ba cấp Đồng, Bạc, Vàng. Người chơi theo dõi tiến độ, nhận XP, mở khung avatar và chia sẻ huy hiệu.

**Kiến trúc** · Flutter hiển thị và lưu bản đọc gần nhất theo UID. Node.js đọc sự kiện đã xác nhận và chấm mốc. MySQL lưu cấp, tiến độ, phần thưởng và trạng thái đồng bộ theo tài khoản.

**Nền triển khai** · Flutter Android, Dart, Node.js/TypeScript, MySQL. `develop` đang ở `b7c5953`. Ghép sau khi Hồ sơ đợt 2 và migration `012` có mặt trên nhánh nền chung, vì huy hiệu dùng mục tiêu tuần, ảnh đại diện, chia sẻ và đồng bộ hồ sơ của đợt đó.

**Mẫu UI đã chọn** · Mẫu 1 cho khối Huy hiệu trong Hồ sơ và mẫu 2 cho bộ sưu tập huy hiệu.

**Cập nhật sau nghiệm thu** · Các quyết định mới về mẫu số, bốn huy hiệu được bật lại và danh sách huy hiệu đang ẩn nằm trong [Huy hiệu hiển thị trong Neuro Play](../../badges-availability.md). Giao diện Hồ sơ dùng một bộ sưu tập huy hiệu.

**Đặc tả** · [Neuro Play Đặc tả hệ thống huy hiệu v2.0](<C:/Users/starg/Downloads/Neuro Play Đặc tả hệ thống huy hiệu.md>). Dùng danh mục mục 3, token mục 4, luồng mục 5–8 và tiêu chí nghiệm thu mục 9–10. Mẫu Claude Artifact chưa mở được trong phiên này. Các đoạn chỉ dẫn nền tảng trong tệp đã được người dùng xác nhận là phần thừa.

## Quyết định đưa vào plan

- Dùng đúng ID, tên, nhóm, mốc và icon trong bảng 40 huy hiệu ở mục 3. Giữ tên đầy đủ ở Chi tiết, tìm kiếm và TalkBack. Khu vực nhỏ giới hạn hai dòng. Mục 3 quy định bảy nhóm, sắp xếp trong từng nhóm, tìm kiếm và cách tính huy hiệu thời gian.
- Bộ đếm hiển thị `số cấp đã đạt / (3 × số huy hiệu đang bật)`, độc lập với tìm kiếm. Nhóm cũng tính số cấp theo công thức đó. Cấp Vàng đã đạt tính đủ ba cấp kể cả khi phần thưởng đang chờ. Huy hiệu thiếu dữ liệu có `enabled=false`, vắng khỏi danh sách và mẫu số.
- Các huy hiệu lục giác giữ hình, viền, màu và Lucide theo tệp đặc tả. Cấp đã mở hiện chữ Đồng, Bạc hoặc Vàng kèm số chấm cấp. Chưa mở hiện chữ và viền đứt. Dùng token chữ có độ tương phản 4,5:1. Chip lọc cao 40dp về mặt hình ảnh và vùng chạm 48dp. Ghi thông báo giấy phép cho các icon được đưa vào app. [Giấy phép Lucide](https://lucide.dev/license)
- Dùng hoàn tất ván theo giờ Việt Nam UTC+7. Đếm phút từ tổng giây rồi làm tròn xuống. Mốc dưới 120 hoặc 180 giây dùng so sánh nghiêm ngặt. Kỷ lục Rubik là thời gian dương nhỏ nhất và so với mốc `≤180/120/90`. Trước ván đầu, giá trị là `null` và tiến độ là 0%. Dùng thời điểm hoàn tất để chấm ngày chơi sớm từ 05:00 đến trước 09:00, mỗi ngày tối đa một lần.
- Chỉ đánh giá từ kết quả đã xác nhận. Dữ liệu hiện có đủ cho ván lưu trên MySQL. Luyện tập Rubik, quét/giải Rubik và những lượt chỉ lưu trên thiết bị có thể hiện tiến độ ước tính nếu app có dữ liệu, nhưng phần thưởng chờ luồng ghi nhận hợp lệ. Mất mạng vẫn xem được bản lưu và xếp yêu cầu nhận thưởng để gửi lại. App không gửi bộ đếm, XP hoặc cấp do thiết bị tự chọn.
- Chuyển khối Huy hiệu trong Hồ sơ sang danh mục mới. Giữ ba huy hiệu cũ đã đạt trong mục **Thành tích trước đây** ngoài bộ đếm cấp mới, cùng hợp đồng `/api/practice/progress` cho bản cũ.
- XP đã nhận đi vào tính cấp của Trang chủ, Hồ sơ, Kết quả Sudoku và bản xem trước chia sẻ. XP huy hiệu dùng trường riêng, phần thưởng gợi ý dùng số dư hiện tại. Khung Vàng dựa trên quyền đã nhận của từng huy hiệu, chỉ đeo theo lựa chọn của người dùng. Ảnh chia sẻ huy hiệu mặc định chỉ gồm tên, cấp và icon; thêm danh tính hay khung đang đeo phải qua luồng quyền riêng tư của Hồ sơ.

## Nguồn dữ liệu và các đợt bật

| Mục đặc tả | Dữ liệu và quy tắc triển khai | Đợt |
| --- | --- | --- |
| #1 `never_tired`, #3 `comeback`, #6 `sunrise`, #10 `point_collector`, #12 `all_rounder` | `scores`, `game_sessions` và kết quả đối kháng đã xác nhận. Dùng ID ván để chống đếm trùng, thời gian chơi và điểm đã lưu, ngày Việt Nam phân biệt. #12 đếm mã trò có ít nhất 10 ván đủ điều kiện. | 1 |
| #2 `enduring_flame`, #4 `quest_warrior` | `reward_events` lấy chuỗi dài nhất của `checkin:%`, đếm biên nhận nhiệm vụ sudoku/ranked. Rương tổng không tính là một nhiệm vụ. | 1 |
| #5 `weekly_goal` | Lưu biên nhận mỗi tuần bắt đầu từ khi có mục tiêu lịch sử. Dùng mục tiêu có hiệu lực lúc chốt, cộng một lần khi số ván đủ. Tuần không có mục tiêu hoặc thiếu lịch sử không đánh giá lại theo mục tiêu hiện tại. | 2 |
| #7 `lightning`, #11 `summit` | Cần cấu hình chuẩn tốc độ và định nghĩa khó nhất theo chế độ có dữ liệu hợp lệ. Không dùng `medium` của Rubik làm độ khó cao nhất mặc định. | 2 |
| #8 `flawless`, #18 `sudoku_clean` | Chỉ đếm ván có phép đo lỗi thực. Hiện Sudoku có dữ liệu phù hợp. Số 0 điền mặc định ở Rubik, Xếp hình, Caro không được tính. | 1 |
| #9 `eagle_eye` | `MAX(scores.score)` với mốc theo đặc tả. Mốc Vàng 2.000 gần như không đạt được với công thức hiện tại. Giữ quy tắc trong danh mục, chờ duyệt ngưỡng có thể đạt trước khi bật. Mốc đề xuất để kiểm tra là 1.900 điểm. | 2 |
| #13–17 `sudoku_master`, `sudoku_easy`, `sudoku_medium`, `sudoku_hard`, `sudoku_speed` | Dùng kết quả Sudoku đã lưu theo độ khó, thời lượng dương và chuẩn 360/600/900 giây từ khuyến nghị hiện có. Chỉ tính kết quả đối kháng vào các chỉ số tương ứng khi máy chủ lưu đủ thời lượng, độ khó hoặc lỗi theo yêu cầu của huy hiệu đó. | 1 |
| #19–23 `rubik_master`, `rubik_speed`, `rubik_record`, `rubik_marathon`, `rubik_daily` | Rubik 3×3 đã lưu, thời gian dưới 180 giây, PB dương nhỏ nhất, tổng thời lượng và ngày duy nhất. Bản giải Rubik dùng công cụ quét không tạo thành tích thời gian. | 1 |
| #24–28 `puzzle_master`, `puzzle_4x4`, `puzzle_fast`, `puzzle_score`, `puzzle_daily` | Dùng ván Xếp hình đã lưu, xác định 4×4 theo kích thước kể cả bản ghi độ khó cũ. Tốc độ dưới 120 giây, điểm tốt nhất và ngày chơi theo kết quả. | 1 |
| #29–34 `caro_god`, `caro_elo`, `caro_streak`, `caro_bot`, `caro_pvp`, `caro_veteran` | Kết hợp ván máy và kết quả đối kháng theo ID. ELO cao nhất lấy lịch sử ELO Caro từ kết quả đã ghi. Hòa hoặc thua ngắt chuỗi thắng. Trận hủy/no-contest không tính. Ván đối kháng bỏ cuộc chỉ tính nếu đã có kết quả rated thắng/thua hợp lệ. #34 đếm thắng và thua. | 1 |
| #35–39 `champion`, `top1`, `climber`, `all_boards`, `monthly` | Dùng bản chốt bảng Toàn cầu theo từng trò/độ khó có dữ liệu theo kỳ. Bảng ELO Caro hiện có toàn thời gian, nên dùng bảng Caro đấu máy theo kỳ nếu đủ dữ liệu. Giữ hạng đồng hạng, bỏ qua bản xem trước và bảng Bạn bè. | 2 |
| #40 `friend_circle` | Đếm số bạn đã chấp nhận khác nhau trong suốt thời gian có dữ liệu, kể cả sau hủy kết bạn. Khởi tạo từ quan hệ đang lưu. Ghi nhận cặp đã chấp nhận trong tương lai. Kết bạn lại cùng UID không tăng. | 1 |

Danh mục đầu tiên dự kiến bật **31 huy hiệu / 93 cấp**. Có thể giảm nếu đối chiếu dữ liệu thật phát hiện thiếu phép đo. Khi triển khai phần còn lại, chốt quyền bật từng rule trên bộ dữ liệu kiểm thử và tăng dần mẫu số đến 120.

## Giao việc và phụ thuộc

Ba sub-agent đã khảo sát dữ liệu, UI và lựa chọn kiểm thử đồng thời. Sau khi duyệt, dùng các worktree riêng trên cùng mốc nền. Người tích hợp chốt hợp đồng, giữ thứ tự gộp và sở hữu các file dùng chung.

| Luồng | Chủ sở hữu khi coding | Phụ thuộc và bàn giao |
| --- | --- | --- |
| Hợp đồng | Điều phối | Danh mục, DTO, fixture bốn trạng thái và phạm vi số liệu. Gộp trước khi tách nhánh. |
| A · Dữ liệu và thưởng | Sub-agent backend | `server/sql/013_badges.sql`, `server/src/badges/`, tự kiểm thử migration, bảo toàn số dư điểm gợi ý. |
| B · Giao diện | Sub-agent Flutter | `app/lib/badges/`, dựng bằng fixture ngay khi hợp đồng ổn định. Bàn giao widget và callback để nối Hồ sơ, điều hướng và làm mới. |
| C · Kiểm thử | Sub-agent QA | Sở hữu `server/integration/badges.mjs`, fixture dùng chung và ma trận nghiệm thu. Thử hai phiên Android và MySQL sau khi gộp A/B. Không cần đợi mã mới để chuẩn bị ma trận ảnh và dữ liệu. |
| Kết nối & nghiệm thu | Điều phối | Nối các file dùng chung về hồ sơ, XP, API, kết quả và chia sẻ. Rà yêu cầu, rà chất lượng, chạy lại kiểm thử trên nhánh kết hợp. |

## Đợt 1 · Bộ huy hiệu có dữ liệu và bốn giao diện

### 1. Khóa hợp đồng và định nghĩa

- [ ] Tạo `server/src/badges/catalog.ts` và `server/src/badges/speed-standards.ts`. Định nghĩa `BadgeDefinition` gồm `id,nameVi,group,icon,metricKey,thresholds,unit,descriptionVi,ctaTarget,lowerIsBetter,enabled`. Giữ dữ liệu mục 3 làm nguồn chuẩn duy nhất. Dùng `evaluateTier(def, value): 0|1|2|3`. Thêm test `server/test/badges.test.mjs` kiểm tra 40 ID riêng, đúng số nhóm, ba mốc, giá trị biên và duy nhất một rule đảo chiều.
- [ ] Chốt JSON mẫu cho `GET /api/badges/me` với `catalogVersion,catalog,progress,badgeXp,pending,backfillNotice,syncedAt`. Tiến độ mỗi huy hiệu có `value,tier,unlockedAt,claimedTiers`. `POST /api/badges/me/claims` gửi `eventId`, trả cùng biên nhận khi retry. `POST /api/badges/me/presentations` lưu một hành động `deferClaim` hoặc xác nhận thông báo backfill theo ID. Dùng fixture mới, B và C đọc cùng DTO đã chốt.
- [ ] Chạy `node --test test/badges.test.mjs` trong `server`. Mỗi rule có ca trước, đúng và sau mốc. Với Rubik, dùng `null → 181 → 180 → 120 → 90` và kết quả chậm hơn sau đó.

### 2. Dữ liệu máy chủ, migration và phần thưởng

- [ ] Tạo `server/sql/013_badges.sql` sau `012`. Lưu tiến độ theo `(user_id,badge_id)` và mốc theo `(user_id,badge_id,tier)` có thời điểm đạt/nhận. Lưu mục thông báo bền theo sự kiện mở và trạng thái `pending/deferred/acknowledged`. Lưu quyền Vàng qua mốc đã nhận và trường khung đang đeo trên hồ sơ. Cập nhật `README.md` và kiểm tra cả nâng cấp từ `012` lẫn schema mới.
- [ ] Triển khai `server/src/badges/read-metrics.ts` từ các nguồn trong bảng, dùng khóa sự kiện gốc. Trong transaction hoàn tất ván, thay đổi điểm danh/nhiệm vụ, kết quả Caro và kết bạn, đánh dấu UID có chỉ số thay đổi. Đồng bộ bộ đếm bằng kết quả đã lưu. Xử lý UID theo lô nhỏ, retry vẫn còn việc cần xử lý, kiểm tra khóa người dùng cùng thứ tự với `server/src/rewards/store.ts` và luồng kết quả hiện tại.
- [ ] Triển khai `server/src/badges/service.ts` và `router.ts`. API dùng xác thực hiện tại và chỉ đọc/nhận cho UID của phiên. Ghi đủ các cấp vượt qua trong một transaction, gộp hiển thị theo lần mở và cấp cao nhất. Từ 0 lên Bạc nhận 60 XP, từ 0 lên Vàng nhận 140 XP và một khung. Nút nhận dùng cùng ID qua hai thiết bị, retry và quá trình tiếp tục sau Back. Các thao tác đọc và “Xem huy hiệu” giữ nguyên XP.
- [ ] Back trên màn Lên cấp lưu yêu cầu nhận đợi và xử lý một lần tại lần vào app hợp lệ tiếp theo. Nếu offline, chờ có mạng rồi gửi bằng cùng ID. Nếu app bị đóng đột ngột trước thao tác Back, mục chờ vẫn mở lại bình thường. Sau khi máy chủ xác nhận, tải lại progress và XP.
- [ ] Viết công việc backfill theo UID có điểm tiếp tục. Duyệt lịch sử trước mốc triển khai, xử lý sự kiện phát sinh trong lúc chạy qua luồng bình thường. Tự ghi nhận các mức lịch sử bằng cùng khóa thưởng, phát một thông báo gộp theo số huy hiệu được mở. Dữ liệu không có chứng cứ về ngày đạt không tạo ngày giả từ các lần xem Hồ sơ.
- [ ] Chạy `npm run build`, `npm test`, `npm run test:auth`, `npm run test:matches` và suite huy hiệu riêng trên schema `_test` ở UTC, với toàn bộ migration theo thứ tự. Các ca gồm claim đồng thời, mất kết nối sau commit, đọc tài khoản khác, backfill chạy lại, ván phát sinh khi backfill, hội đủ mốc 0→Vàng và không đổi số dư điểm gợi ý.

### 3. Bốn giao diện Flutter

- [ ] Tạo `app/lib/badges/badge_theme.dart`, `badge_icon.dart`, `badge_models.dart`, `badge_controller.dart`. Vẽ hình 100×100 co giãn bằng Flutter, dùng đúng token và đường nét. Cache theo UID, bỏ phản hồi cũ khi đổi phiên đăng nhập. Lưu/khôi phục yêu cầu nhận đang chờ từ bản đọc gần nhất.
- [ ] Tạo `badge_profile_section.dart`, `badge_collection_screen.dart`, `badge_detail_screen.dart` và `badge_level_up_screen.dart`. Hồ sơ có ba thẻ đều nhau. Ưu tiên tiến độ gần cấp kế tiếp, sau đó cấp cao hơn rồi thứ tự danh mục. Tài khoản mới dùng #1, #2, #7 hoặc huy hiệu bật đầu tiên thay #7 nếu đang tắt. Nếu còn ít hơn ba huy hiệu chưa Vàng, điền chỗ trống bằng huy hiệu Vàng theo thứ tự danh mục.
- [ ] Bộ sưu tập có bảy nhóm, lọc chip cuộn ngang có mờ mép, tìm theo tên không phân biệt hoa/thường và hỗ trợ bỏ dấu. Trong nhóm, cấp đã mở cao hơn lên trước, huy hiệu chưa mở xếp theo tỷ lệ tiến độ giảm dần. Giữ thứ tự ID danh mục khi hòa. Lưới ba cột ở 390dp và 360dp mặc định, icon 72dp tại 360dp, hai cột từ cỡ chữ 130%.
- [ ] Chi tiết hiển thị mốc, điều kiện, phần thưởng và cấp hiện tại. Với nhiều mốc, làm nổi mốc kế tiếp. Huy hiệu Rubik thời gian dùng `mốc / giá trị`, hiển thị chênh lệch giây cần giảm. Khi đạt Vàng, hiện trạng thái hoàn tất và CTA chia sẻ. Với cấp thấp hơn, CTA dẫn đúng trò, nhiệm vụ, mục tiêu tuần, bảng xếp hạng hoặc Bạn bè theo rule. Thanh hành động đáy không che dòng cuối.
- [ ] Màn Lên cấp dùng một hàng đợi mỗi tài khoản, chỉ xuất hiện ở Kết quả hoặc Trang chủ sau ván. Tôn trọng giảm chuyển động, không bật phóng, nhấp nháy hoặc rung khi người dùng giảm chuyển động. Số XP hiển thị là tổng các cấp thực sự chờ nhận. Route Chi tiết tạm dừng việc trình bày phần thưởng tiếp theo cho đến khi quay lại điểm hiển thị hợp lệ.
- [ ] Chạy `flutter test test/badges/`. Kiểm tra ba thẻ Hồ sơ, lọc rỗng, tìm kiếm có/không dấu, danh mục tắt, thẻ chưa mở, cấp Bạc, Vàng, skeleton, ngoại tuyến, lỗi khi chưa có cache, chuyển tài khoản, chữ 150%, giảm chuyển động và TalkBack.

### 4. Nối Hồ sơ, XP, chia sẻ và kiểm thử bản ghép

- [ ] Điều phối thay khối cũ ở `app/lib/scores/profile_pane.dart`, nối controller ở `app/lib/core/api_client.dart` và `app/lib/game_home.dart`. Tận dụng điều hướng và refresh sau kết quả hiện có. Tái dùng phần chọn avatar trong `app/lib/scores/profile_avatar.dart` và luồng chia sẻ PNG trong `app/lib/scores/profile_share.dart`.
- [ ] Cập nhật phép tính XP chung ở `app/lib/core/practice_progress.dart`. Dùng cùng kết quả tại `home_progress.dart`, `profile_widgets.dart`, `sudoku_result.dart` và bản xem trước chia sẻ. Chỉ cộng badge XP máy chủ đã ghi nhận, bảo toàn XP nhiệm vụ và điểm mua gợi ý.
- [ ] Chạy `flutter analyze`, `flutter test`, build APK release dùng API/schema QA. Kiểm tra APK debug trên hai giả lập với một tài khoản, một tài khoản khác, mạng ngắt giữa nhận thưởng và phản hồi, lỗi kết nối sau restart. So sánh số cấp, XP, khung, biên nhận MySQL và số dư điểm gợi ý. Test thêm đăng xuất/đổi tài khoản, lượt đang chơi và phần thưởng từ ngày cũ.
- [ ] Chụp ảnh theo danh sách bên dưới. Rà lần lượt theo đặc tả và chất lượng mã. Chỉ chạy migration trên MySQL chính khi có yêu cầu triển khai.

## Đợt 2 · Mục tiêu tuần, kỹ năng đa trò và xếp hạng

### 5. Tuần mục tiêu và các chỉ số cần hoàn thiện

- [ ] Lưu phiên bản mục tiêu theo tuần và biên nhận hoàn tất có khóa `(user_id,week_start)` trong migration kế tiếp. Chốt tuần Việt Nam bằng khoảng `[Thứ Hai 00:00, Thứ Hai kế tiếp 00:00)`. Kiểm tra đổi mục tiêu giữa tuần, mục tiêu trống, ván đúng ranh giới và chạy chốt lặp.
- [ ] Bổ sung chuẩn tốc độ của từng chế độ từ dữ liệu thực phù hợp, chính sách độ khó cao nhất và mốc Vàng của #9 sau khi duyệt quyết định cân bằng điểm. Chạy ca sát mốc, dữ liệu cũ có thời gian 0, chế độ chưa có phép đo và ít nhất một fixture hợp lệ có thể đạt cả ba cấp. Chỉ bật #7/#9/#11 sau khi các ca đạt.

### 6. Chốt xếp hạng theo kỳ

- [ ] Tách phần xếp hạng gốc dùng chung từ `server/src/scores/query.ts` để ghi kết quả chốt toàn cầu. Job chốt dùng period start, cutoff và thứ hạng đồng hạng hiện tại. Chỉ nhận kết quả hoàn tất và đã ghi trước cutoff. Có thể chạy bù kỳ bị lỡ. Sau khi chốt, kết quả đến muộn không đổi phần thưởng của kỳ đã đóng.
- [ ] Áp dụng khóa đếm. #35 và #37 tối đa một lần mỗi tuần, #36 tối đa một lần cho mỗi kỳ tuần hoặc tháng, #39 tối đa một lần mỗi tháng. #38 đếm mã trò từng lọt Top 10 tuần, không đếm biến thể độ khó. #37 so hai kỳ liền nhau trên cùng bảng với thứ hạng hợp lệ ở cả hai kỳ. Kiểm tra đồng hạng ở ngưỡng, lên đúng 3 hạng, chưa có hạng kỳ trước, nhiều biến thể cùng đạt và mốc cuối tháng. Bật #35–39 sau khi job và phục hồi chạy bù đạt nghiệm thu.
- [ ] Rà danh mục đủ 40 × 3, kiểm tra tập ẩn/hiện theo từng cờ, kiểm thử nâng phiên bản từ đợt 1 với tài khoản đã nhận thưởng. Rà riêng tốc độ query/backfill trên dữ liệu nhiều ván trước khi đề xuất lên MySQL chính.

## Kiểm tra giao diện Android

Ảnh được chụp trên bản QA bằng dữ liệu riêng, mốc tham chiếu 1080×2400. Chụp theo thứ tự và kiểm tra không có cắt ở vùng thanh hệ thống.

1. Hồ sơ, ba thẻ và thanh tiến độ.
2. Bộ sưu tập đầu danh sách, bộ lọc Tất cả.
3. Cuối bộ sưu tập và bộ lọc Kỹ năng.
4. Chi tiết cấp Bạc. Dùng fixture theo danh mục chính thức, chẳng hạn Bất Tận Đế Vương 240/300 phút. Kiểm thêm ca thanh có tỷ lệ đúng 50% ở fixture.
5. Chi tiết chưa mở.
6. Chi tiết cấp Vàng và CTA chia sẻ.
7. Lên cấp Bạc → Vàng qua fixture dành cho QA. Xác nhận không lộ nút debug trên release.
8. Skeleton, tài khoản mới, không có kết quả tìm kiếm và bản lưu ngoại tuyến.
9. Bộ sưu tập và Chi tiết ở chữ 150%, vùng chạm 48dp, đọc đầy đủ bằng TalkBack.
10. Bộ sưu tập ở 360dp và màn Lên cấp khi hệ thống bật giảm chuyển động.

### Hai mẫu UI để đối chiếu

- **Mẫu 1 · Duolingo Achievements**. Tham khảo vị trí bộ sưu tập trong Hồ sơ và cách tạo điểm nhấn cho mốc mới. [Ảnh Hồ sơ trước và sau](https://storage.ghost.io/c/7a/33/7a33d0f4-927d-4fe8-a6bf-96131b5e76d4/content/images/2023/12/before-after.png) · [Bài giới thiệu](https://blog.duolingo.com/achievement-badges/)
- **Mẫu 2 · PlayStation Trophies**. Tham khảo cách người chơi nhận biết cấp gắn với từng thành tích trong danh sách. [Ảnh trong hướng dẫn chính thức](https://www.playstation.com/en-us/support/games/trophies-ps-games-pc/)

Biểu tượng, tên gọi, màu và bố cục cuối cùng lấy từ đặc tả Neuro Play. Hai mẫu bổ sung tham chiếu cho phân cấp và cách trình bày.
