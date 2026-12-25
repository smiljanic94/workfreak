"use client";

import { useState } from "react";

import { dec, fmt } from "./format";
import { Icon } from "./Icon";

const ingredients = [
  {
    name: "Ćuretina na žaru",
    grams: 180,
    kcal: 250,
    protein: 46,
    carbs: 0,
    fat: 7,
  },
  {
    name: "Pečeni krompir",
    grams: 220,
    kcal: 250,
    protein: 5,
    carbs: 44,
    fat: 6,
  },
  {
    name: "Salata sa uljem",
    grams: 150,
    kcal: 110,
    protein: 1,
    carbs: 4,
    fat: 10,
  },
];

// Gram proteina i ugljenih hidrata nosi 4 kcal, a gram masti 9.
const macros = [
  { key: "protein", label: "Proteini", kcal: 4, color: "#86ab62" },
  { key: "carbs", label: "Ugljeni hidrati", kcal: 4, color: "#e2b548" },
  { key: "fat", label: "Masti", kcal: 9, color: "#ad8fca" },
] as const;

/** Pregled procene sa slike: porcija ide u četvrtinama, a sastojak može da se izbaci. */
export function MealDemo() {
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
    <div
      className="card meal"
      role="group"
      aria-label="Primer procene obroka sa slike"
    >
      <div className="meal-head">
        <span>
          <small>Procena sa slike</small>
          <strong>Ćuretina, krompir i salata</strong>
        </span>
        <div className="stepper">
          <button
            type="button"
            className="round"
            aria-label="Manja porcija"
            disabled={quarters <= 1}
            onClick={() => setQuarters(quarters - 1)}
          >
            <Icon name="minus" size={18} stroke={2.2} />
          </button>
          <strong>{dec(factor, 2).replace(/,?0+$/, "")} ×</strong>
          <button
            type="button"
            className="round"
            aria-label="Veća porcija"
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
                {m.label}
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
            <li key={item.name} data-off={off}>
              <span>
                <strong>{item.name}</strong>
                <small>{Math.round(item.grams * factor)} g</small>
              </span>
              <span className="kcal">{fmt(item.kcal * factor)} kcal</span>
              <button
                type="button"
                className="round"
                aria-label={
                  off ? `Vrati: ${item.name}` : `Nije na tanjiru: ${item.name}`
                }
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
