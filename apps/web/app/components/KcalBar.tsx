/** Traka od dvanaest delova sa gornje kartice u aplikaciji. */
export function KcalBar({
  eaten,
  goal,
  label,
}: {
  eaten: number;
  goal: number;
  label: string;
}) {
  const filled = Math.round(Math.min(1, eaten / goal) * 12);
  return (
    <div className="kcal-bar" role="img" aria-label={label}>
      {Array.from({ length: 12 }, (_, i) => (
        <span key={i} data-on={i < filled} />
      ))}
    </div>
  );
}
