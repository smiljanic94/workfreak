"use client";

import { useState } from "react";

import type { Dict } from "../i18n";
import { fill, type Lang } from "../i18n/langs";
import { numbers } from "./format";
import { Icon } from "./Icon";

const ingredients = [
  {
    key: "turkey",
    grams: 180,
    kcal: 250,
    protein: 46,
    carbs: 0,
    fat: 7,
  },
  {
    key: "potato",
    grams: 220,
    kcal: 250,
    protein: 5,
    carbs: 44,
    fat: 6,
  },
  {
    key: "salad",
    grams: 150,
    kcal: 110,
    protein: 1,
    carbs: 4,
    fat: 10,
  },
] as const;

// Gram proteina i ugljenih hidrata nosi 4 kcal, a gram masti 9.
const macros = [
  { key: "protein", kcal: 4, color: "#86ab62" },
  { key: "carbs", kcal: 4, color: "#e2b548" },
  { key: "fat", kcal: 9, color: "#ad8fca" },
] as const;

/** Pregled procene sa slike: porcija ide u četvrtinama, a sastojak može da se izbaci. */
export function MealDemo({ lang, t }: { lang: Lang; t: Dict["meal"]["demo"] }) {
  const { fmt, short } = numbers(lang);
  const [quarters, setQuarters] = useState(4);
  const [removed, setRemoved] = useState<number[]>([]);
  const factor = quarters / 4;
  const kept = ingredients.filter((_, i) => !removed.includes(i));
  const sum = (key: "kcal" | "protein" | "carbs" | "fat") =>
    kept.reduce((total, item) => total + item[key] * factor, 0);
  const toggle = (i: number) =>
    setRemoved(
      removed.includes(i) ? removed.filter((n) => n !== i) : [...removed, i]
    );

  const energy = macros.map((m) => sum(m.key) * m.kcal);
  const total = energy.reduce((a, b) => a + b, 0);
  const share = energy.map((e) => (total ? (e / total) * 100 : 0));

  return (
    <div className="card meal" role="group" aria-label={t.label}>
      <div className="meal-head">
        <span>
          <small>{t.estimate}</small>
          <strong>{t.name}</strong>
        </span>
        <div className="stepper">
          <button
            type="button"
            className="round"
            aria-label={t.smaller}
            disabled={quarters <= 1}
            onClick={() => setQuarters(quarters - 1)}
          >
            <Icon name="minus" size={18} stroke={2.2} />
          </button>
          <strong>{short(factor)} ×</strong>
          <button
            type="button"
            className="round"
            aria-label={t.larger}
            disabled={quarters >= 8}
            onClick={() => setQuarters(quarters + 1)}
          >
            <Icon name="plus" size={18} stroke={2.2} />
          </button>
        </div>
      </div>

      <div className="meal-total">
        <div className="ring">
          <svg viewBox="0 0 120 120" aria-hidden="true">
            <circle cx="60" cy="60" r="51" pathLength="100" />
            {macros.map((m, i) => (
              <circle
                key={m.key}
                cx="60"
                cy="60"
                r="51"
                pathLength="100"
                style={{
                  stroke: m.color,
                  strokeDasharray: `${Math.max(0, share[i] - 1.2)} 100`,
                  strokeDashoffset: -share
                    .slice(0, i)
                    .reduce((a, b) => a + b, 0),
                  opacity: share[i] ? 1 : 0,
                }}
              />
            ))}
          </svg>
          <span aria-live="polite">
            <strong>{fmt(Math.round(sum("kcal") / 10) * 10)}</strong>
            kcal
          </span>
        </div>
        <dl className="macros">
          {macros.map((m) => (
            <div key={m.key}>
              <dt>
                <i style={{ background: m.color }} />
                {t[m.key]}
              </dt>
              <dd>{Math.round(sum(m.key))} g</dd>
            </div>
          ))}
        </dl>
      </div>

      <ul className="ingredients">
        {ingredients.map((item, i) => {
          const off = removed.includes(i);
          return (
            <li key={item.key} data-off={off}>
              <span>
                <strong>{t[item.key]}</strong>
                <small>{Math.round(item.grams * factor)} g</small>
              </span>
              <span className="kcal">{fmt(item.kcal * factor)} kcal</span>
              <button
                type="button"
                className="round"
                aria-label={fill(off ? t.restore : t.remove, t[item.key])}
                onClick={() => toggle(i)}
              >
                <Icon name={off ? "plus" : "close"} size={16} stroke={2.2} />
              </button>
            </li>
          );
        })}
      </ul>
    </div>
  );
}
