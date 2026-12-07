import { caroSide } from '../ranked/rules.ts';

export function caroWinningLine(board: string, lastCell: number) {
  const mark = board[lastCell];
  const row = Math.floor(lastCell / caroSide);
  const column = lastCell % caroSide;
  const directions = [[0, 1], [1, 0], [1, 1], [1, -1]] as const;
  for (const [dr, dc] of directions) {
    const collect = (direction: 1 | -1) => {
      const cells: number[] = [];
      let r = row + dr * direction;
      let c = column + dc * direction;
      while (r >= 0 && c >= 0 && r < caroSide && c < caroSide && board[r * caroSide + c] === mark) {
        cells.push(r * caroSide + c);
        r += dr * direction;
        c += dc * direction;
      }
      return cells;
    };
    const line = [...collect(-1).reverse(), lastCell, ...collect(1)];
    if (line.length >= 5) return line;
  }
  return [];
}
