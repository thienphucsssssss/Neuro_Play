export type BadgeTier = 0 | 1 | 2 | 3;
export type EarnedBadgeTier = Exclude<BadgeTier, 0>;
export type BadgeGroup = 'dedication' | 'skill' | 'sudoku' | 'rubik' | 'puzzle' | 'caro' | 'ranking';

export interface BadgeDefinition {
  id: string;
  nameVi: string;
  group: BadgeGroup;
  icon: string;
  metricKey: string;
  thresholds: readonly [number, number, number];
  unit: string;
  descriptionVi: string;
  ctaTarget: string;
  lowerIsBetter: boolean;
  enabled: boolean;
}

type CatalogRow = readonly [
  id: string, nameVi: string, group: BadgeGroup, icon: string, thresholds: BadgeDefinition['thresholds'],
  unit: string, descriptionVi: string, ctaTarget: string, lowerIsBetter: boolean, enabled: boolean,
];

const catalogRows: readonly CatalogRow[] = [
  ["never_tired","Bất Tận Đế Vương","dedication","hourglass",[120,180,300],"phút","Tích lũy thời gian chơi ở các ván đã lưu.","leaderboard",false,true],
  ["enduring_flame","Hỏa Long Bất Diệt","dedication","flame",[3,7,30],"ngày","Giữ chuỗi điểm danh liên tiếp để đạt mốc mới.","checkIn",false,true],
  ["comeback","Thường Triều Vương Giả","dedication","calendar-check",[5,20,60],"ngày","Hoàn thành ván vào nhiều ngày khác nhau.","leaderboard",false,true],
  ["quest_warrior","Kỵ Sĩ Sứ Mệnh","dedication","flag",[5,25,100],"nhiệm vụ","Hoàn thành nhiệm vụ ngày để tiến tới các mốc.","missions",false,true],
  ["weekly_goal","Tể Tướng Kỷ Luật","dedication","list-checks",[1,4,12],"tuần","Đạt mục tiêu số ván trong các tuần đã chốt.","weeklyGoal",false,true],
  ["sunrise","Hoàng Đế Bình Minh","dedication","sunrise",[3,15,50],"ngày","Hoàn thành ván từ 05:00 đến trước 09:00 giờ Việt Nam.","sudoku",false,true],
  ["lightning","Thiên Lôi Thần Tốc","skill","zap",[5,25,100],"ván","Hoàn thành Sudoku, Rubik hoặc Xếp hình nhanh hơn thời gian chuẩn.","sudoku",false,true],
  ["flawless","Kim Giáp Vô Lỗi","skill","shield-check",[3,15,50],"ván","Hoàn thành các ván có ghi số lỗi mà không mắc lỗi.","sudoku",false,true],
  ["eagle_eye","Long Nhãn Tối Thượng","skill","eye",[1000,1500,2000],"điểm","Lập điểm cao nhất trong một ván đã lưu.","sudoku",false,true],
  ["point_collector","Ngân Khố Hoàng Gia","skill","coins",[5000,25000,100000],"điểm","Tích lũy điểm thành tích từ các ván đã lưu.","leaderboard",false,true],
  ["summit","Chinh Phục Đỉnh Cao","skill","mountain-snow",[3,15,50],"ván","Hoàn thành Sudoku Khó, Xếp hình 4×4 hoặc Caro Khó với máy.","sudoku",false,true],
  ["all_rounder","Toàn Năng Đại Sư","skill","layout-grid",[2,3,4],"trò","Hoàn thành ít nhất 10 ván ở nhiều trò khác nhau.","leaderboard",false,true],
  ["sudoku_master","Đại Kiện Tướng Sudoku","sudoku","grid-3x3",[10,50,200],"ván","Hoàn thành các ván Sudoku đã lưu.","sudoku",false,true],
  ["sudoku_easy","Thái Thú Nhập Môn","sudoku","sprout",[10,40,150],"ván","Hoàn thành các ván Sudoku độ Dễ.","sudoku",false,true],
  ["sudoku_medium","Tướng Quân Trung Nguyên","sudoku","compass",[10,40,150],"ván","Hoàn thành các ván Sudoku độ Vừa.","sudoku",false,true],
  ["sudoku_hard","Hoàng Đế Cực Khó","sudoku","castle",[5,25,100],"ván","Hoàn thành các ván Sudoku độ Khó.","sudoku",false,true],
  ["sudoku_speed","Kỵ Binh Chớp Nhoáng","sudoku","timer",[3,15,50],"ván","Giải Sudoku nhanh hơn chuẩn của độ khó.","sudoku",false,true],
  ["sudoku_clean","Quân Sư Bất Sai","sudoku","check-check",[3,15,50],"ván","Giải Sudoku mà không mắc lỗi.","sudoku",false,true],
  ["rubik_master","Đại Sư Ma Phương","rubik","box",[10,50,200],"ván","Hoàn thành các ván Rubik 3×3 đã lưu.","rubik",false,true],
  ["rubik_speed","Thiên Tốc Ma Phương","rubik","gauge",[3,15,50],"ván","Giải Rubik 3×3 trong dưới 3 phút.","rubik",false,true],
  ["rubik_record","Kỷ Lục Gia Thiên Hạ","rubik","medal",[180,120,90],"giây","Rút ngắn thời gian tốt nhất khi giải Rubik 3×3.","rubik",true,true],
  ["rubik_marathon","Trường Chinh Ma Phương","rubik","route",[30,120,300],"phút","Tích lũy thời gian ở các ván Rubik 3×3 đã lưu.","rubik",false,true],
  ["rubik_daily","Cận Vệ Ma Phương","rubik","calendar-heart",[3,10,30],"ngày","Hoàn thành Rubik 3×3 vào nhiều ngày khác nhau.","rubik",false,true],
  ["puzzle_master","Đại Sư Xếp Hình","puzzle","puzzle",[10,50,200],"ván","Hoàn thành các ván Xếp hình đã lưu.","puzzle",false,true],
  ["puzzle_4x4","Chúa Tể Tứ Phương","puzzle","grid-2x2",[5,20,80],"ván","Hoàn thành các ván Xếp hình cỡ 4×4.","puzzle",false,true],
  ["puzzle_fast","Thánh Thủ Tốc Ghép","puzzle","rocket",[3,15,50],"ván","Hoàn thành một ván Xếp hình trong dưới 2 phút.","puzzle",false,true],
  ["puzzle_score","Hầu Tước Điểm Cao","puzzle","gem",[600,900,1200],"điểm","Lập điểm cao nhất trong một ván Xếp hình.","puzzle",false,true],
  ["puzzle_daily","Cận Thần Xếp Hình","puzzle","calendar-days",[3,10,30],"ngày","Hoàn thành Xếp hình vào nhiều ngày khác nhau.","puzzle",false,true],
  ["caro_god","Chiến Thần Cờ Caro","caro","hash",[5,25,100],"ván","Thắng các ván Cờ Caro đã lưu.","caro",false,true],
  ["caro_elo","Đại Kiện Tướng ELO","caro","trending-up",[1100,1300,1600],"ELO","Đạt mốc ELO cao nhất trong Cờ Caro đối kháng.","caro",false,true],
  ["caro_streak","Vô Địch Liên Thắng","caro","flame-kindling",[3,5,10],"ván","Thắng liên tiếp các ván Cờ Caro đã lưu.","caro",false,true],
  ["caro_bot","Kẻ Hủy Diệt Cỗ Máy","caro","bot",[5,25,100],"ván","Thắng các ván Cờ Caro đấu máy.","caro",false,true],
  ["caro_pvp","Quyết Đấu Hoàng Gia","caro","swords",[3,15,50],"ván","Thắng người chơi khác trong Cờ Caro đối kháng.","caro",false,true],
  ["caro_veteran","Lão Tướng Bàn Cờ","caro","landmark",[10,50,200],"ván","Chơi các ván thắng hoặc thua trong Cờ Caro.","caro",false,true],
  ["champion","Quán Quân Tuần","ranking","trophy",[1,5,15],"tuần","Lọt Top 3 ở bảng xếp hạng tuần đã chốt.","leaderboard",false,false],
  ["top1","Đế Vương Bảng Vàng","ranking","crown",[1,3,10],"kỳ","Đứng hạng nhất ở bảng tuần hoặc tháng đã chốt.","leaderboard",false,false],
  ["climber","Kẻ Thăng Thiên","ranking","chevrons-up",[1,5,15],"tuần","Tăng ít nhất 3 hạng so với tuần liền trước.","leaderboard",false,false],
  ["all_boards","Bá Chủ Đa Bảng","ranking","layers",[1,2,4],"trò","Lọt Top 10 tuần ở nhiều trò khác nhau.","leaderboard",false,false],
  ["monthly","Thủ Lĩnh Tháng","ranking","calendar-range",[1,3,10],"tháng","Lọt Top 10 ở bảng xếp hạng tháng đã chốt.","leaderboard",false,false],
  ["friend_circle","Hoàng Hữu Kết Giao","ranking","handshake",[1,5,20],"bạn","Kết nối với những người bạn khác nhau.","friends",false,true],
];

export const badgeCatalog: readonly BadgeDefinition[] = catalogRows.map(
  ([id, nameVi, group, icon, thresholds, unit, descriptionVi, ctaTarget, lowerIsBetter, enabled]) => ({
    id, nameVi, group, icon, metricKey: id, thresholds, unit, descriptionVi, ctaTarget, lowerIsBetter, enabled,
  }),
);

export function evaluateTier(definition: BadgeDefinition, value: number | null): BadgeTier {
  if (value === null || !Number.isFinite(value) || value < 0 || (definition.lowerIsBetter && value === 0)) return 0;
  const reached = (threshold: number) => definition.lowerIsBetter ? value <= threshold : value >= threshold;
  const [bronze, silver, gold] = definition.thresholds;
  if (reached(gold)) return 3;
  if (reached(silver)) return 2;
  return reached(bronze) ? 1 : 0;
}

export function xpForTier(tier: BadgeTier): number {
  return [0, 20, 40, 80][tier];
}
