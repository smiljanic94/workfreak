import { fmt } from "./format";

/** Traka od dvanaest delova sa gornje kartice u aplikaciji. */
export function KcalBar({ eaten, goal }: { eaten: number; goal: number }) {
  const filled = Math.round(Math.min(1, eaten / goal) * 12);
  return (
    <div
      className="kcal-bar"
      role="img"
      aria-label={`Uneto ${fmt(eaten)} od ${fmt(goal)} kcal`}
    >
      {Array.from({ length: 12 }, (_, i) => (
        <span key={i} data-on={i < filled} />
      ))}
    </div>
  );
}
