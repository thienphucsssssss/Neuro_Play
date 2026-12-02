const units = [
  ...Array.from({ length: 9 }, (_, row) => Array.from({ length: 9 }, (_, col) => row * 9 + col)),
  ...Array.from({ length: 9 }, (_, col) => Array.from({ length: 9 }, (_, row) => row * 9 + col)),
  ...Array.from({ length: 9 }, (_, box) => Array.from({ length: 9 }, (_, i) =>
    (Math.floor(box / 3) * 3 + Math.floor(i / 3)) * 9 + box % 3 * 3 + i % 3)),
];
const cellUnits = Array.from({ length: 81 }, (_, index) => units.filter((unit) => unit.includes(index)));

export interface CoachStep {
  technique: 'nakedSingle' | 'hiddenSingle' | 'candidates';
  targetCell: number;
  candidates: number[];
  unit?: number;
}

function options(board: number[], cell: number) {
  const used = new Set(cellUnits[cell].flatMap((unit) => unit.map((peer) => board[peer])));
  return Array.from({ length: 9 }, (_, i) => i + 1).filter((value) => !used.has(value));
}

export function validateCoachStep(board: number[], step: CoachStep): boolean {
  if (board[step.targetCell] !== 0) return false;
  const choices = options(board, step.targetCell);
  if (step.technique === 'hiddenSingle') {
    const unit = units[step.unit ?? -1];
    const [digit] = step.candidates;
    return step.candidates.length === 1 && !!unit?.includes(step.targetCell) && choices.includes(digit) &&
      unit.every((peer) => peer === step.targetCell || board[peer] !== 0 || !options(board, peer).includes(digit));
  }
  return step.unit === undefined && choices.length > 0 && choices.length === step.candidates.length &&
    choices.every((digit, index) => digit === step.candidates[index]) &&
    (step.technique === 'nakedSingle' ? choices.length === 1 : choices.length > 1);
}

const explanations: Record<CoachStep['technique'], [string, string]> = {
  nakedSingle: [
    'Đối chiếu hàng, cột và khối của ô được đánh dấu. Những số đã có loại trừ mọi khả năng trừ một.',
    'Hãy nhìn những ô cùng hàng, cột và khối. Sau khi bỏ các số đã xuất hiện, ô được chọn chỉ còn một khả năng.',
  ],
  hiddenSingle: [
    'Tìm những ô có thể chứa cùng một số trong vùng được đánh dấu. Chỉ ô được chọn còn có thể nhận số đó.',
    'Xét các ô trống khác trong vùng được đánh dấu. Các hàng, cột hoặc khối liên quan loại số đó khỏi từng ô, chỉ để lại một vị trí.',
  ],
  candidates: [
    'Đối chiếu các số đã có trong hàng, cột và khối. Dùng phần còn lại để tiếp tục rà soát.',
    'Hãy gạch các số đã xuất hiện ở cùng hàng, cột hoặc khối. Ô này vẫn còn nhiều khả năng.',
  ],
};

type Context = { technique: CoachStep['technique']; choices: readonly string[] };
type ChooseExplanation = (context: Context) => Promise<unknown>;
type Explanation = { source: 'ai' | 'local'; explanation: string };

export function makeSudokuCoach(choose?: ChooseExplanation) {
  const cache = new Map<string, Explanation>();
  const inFlight = new Map<string, Promise<Explanation>>();
  return {
    async explain(board: number[], step: CoachStep): Promise<Explanation> {
      const choices = explanations[step.technique];
      const fallback = { source: 'local', explanation: choices[0] } as const;
      if (!choose) return fallback;

      const key = JSON.stringify([board.join(''), step.technique, step.targetCell, step.candidates, step.unit]);
      const cached = cache.get(key);
      if (cached) return cached;
      const existing = inFlight.get(key);
      if (existing) return existing;
      if (inFlight.size >= 4) return fallback;

      const request = (async (): Promise<Explanation> => {
        try {
          const chosen = await choose({ technique: step.technique, choices });
          if (typeof chosen !== 'string' || !choices.includes(chosen)) return fallback;
          const result = { source: 'ai', explanation: chosen } as const;
          if (cache.size >= 256) cache.delete(cache.keys().next().value!);
          cache.set(key, result);
          return result;
        } catch {
          return fallback;
        }
      })();
      inFlight.set(key, request);
      try {
        return await request;
      } finally {
        inFlight.delete(key);
      }
    },
  };
}

const groqEndpoint = 'https://api.groq.com/openai/v1/chat/completions';
const groqModel = 'openai/gpt-oss-20b';

export function coachFromEnvironment(env = process.env): ReturnType<typeof makeSudokuCoach> {
  const key = env.COACH_LLM_KEY?.trim();
  const url = env.COACH_LLM_URL?.trim() || groqEndpoint;
  const model = env.COACH_LLM_MODEL?.trim() || (url === groqEndpoint ? groqModel : undefined);
  if (!key || !model) return makeSudokuCoach();
  const endpoint = URL.parse(url);
  if (!endpoint || endpoint.username || endpoint.password ||
      (endpoint.protocol !== 'https:' && !(endpoint.protocol === 'http:' && endpoint.hostname === '127.0.0.1'))) {
    return makeSudokuCoach();
  }
  return makeSudokuCoach(async ({ technique, choices }) => {
    const response = await fetch(endpoint, {
      method: 'POST',
      redirect: 'error',
      signal: AbortSignal.timeout(5000),
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        model,
        messages: [
          { role: 'system', content: 'Chọn cách diễn giải dễ hiểu cho người đang học Sudoku. Chỉ trả JSON dạng {"choice":0} hoặc {"choice":1}.' },
          { role: 'user', content: JSON.stringify({ technique, choices }) },
        ],
      }),
    });
    if (!response.ok) {
      await response.body?.cancel();
      return null;
    }
    const output = await response.json() as { choices?: { message?: { content?: unknown } }[] };
    const content = output.choices?.[0]?.message?.content;
    if (typeof content !== 'string' || content.length > 64) return null;
    const parsed: unknown = JSON.parse(content);
    if (typeof parsed !== 'object' || parsed === null || !('choice' in parsed) || Object.keys(parsed).length !== 1) {
      return null;
    }
    return parsed.choice === 0 || parsed.choice === 1 ? choices[parsed.choice] : null;
  });
}
