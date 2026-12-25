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

  return (
    <div
      className="card meal"
      role="group"
      aria-label="Primer procene obroka sa slike"
    >
      <div className="meal-head">
        <Plate removed={removed} />
        <div>
          <span className="label">Procena sa slike</span>
          <strong>Ćuretina, krompir i salata</strong>
        </div>
      </div>

      <div className="meal-total">
        <span aria-live="polite">
          <strong>{fmt(Math.round(sum("kcal") / 10) * 10)}</strong> kcal
        </span>
        <div className="stepper">
          <button
            type="button"
            className="round"
            aria-label="Manja porcija"
            disabled={quarters <= 1}
            onClick={() => setQuarters(quarters - 1)}
          >
            <Icon name="minus" size={20} stroke={2.6} />
          </button>
          <span>
            <strong>{dec(factor, 2).replace(/,?0+$/, "")} ×</strong>
            porcija
          </span>
          <button
            type="button"
            className="round"
            aria-label="Veća porcija"
            disabled={quarters >= 8}
            onClick={() => setQuarters(quarters + 1)}
          >
            <Icon name="plus" size={20} stroke={2.6} />
          </button>
        </div>
      </div>

      <dl className="macros">
        <div style={{ background: "var(--sage)" }}>
          <dt>Proteini</dt>
          <dd>{Math.round(sum("protein"))} g</dd>
        </div>
        <div style={{ background: "var(--butter)" }}>
          <dt>Ugljeni h.</dt>
          <dd>{Math.round(sum("carbs"))} g</dd>
        </div>
        <div style={{ background: "var(--lilac)" }}>
          <dt>Masti</dt>
          <dd>{Math.round(sum("fat"))} g</dd>
        </div>
      </dl>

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
                <Icon name={off ? "plus" : "close"} size={18} stroke={2.4} />
              </button>
            </li>
          );
        })}
      </ul>
    </div>
  );
}

/** Tanjir odozgo; sastojak koji izbaciš nestane i sa crteža. */
function Plate({ removed }: { removed: number[] }) {
  const shown = (i: number) => ({ opacity: removed.includes(i) ? 0.12 : 1 });
  return (
    <svg
      className="plate"
      viewBox="0 0 120 120"
      role="img"
      aria-label="Tanjir sa ćuretinom, krompirom i salatom"
    >
      <rect width="120" height="120" rx="28" fill="#d3e4ee" />
      <circle cx="62" cy="65" r="47" fill="#071952" opacity=".12" />
      <circle cx="60" cy="60" r="47" fill="#fff" />
      <circle cx="60" cy="60" r="36" fill="#f2efe9" />
      <g style={shown(0)}>
        <path
          d="M34 50c2-14 18-20 29-14 9 5 8 17-1 21-10 4-30 6-28-7z"
          fill="#c98a55"
        />
        <path
          d="M42 46l6 9M50 42l6 10M58 40l5 9"
          stroke="#8d5a30"
          strokeWidth="2.5"
          strokeLinecap="round"
        />
      </g>
      <g style={shown(1)} fill="#eebf5e">
        <ellipse cx="44" cy="73" rx="8" ry="6" />
        <ellipse cx="58" cy="81" rx="8" ry="6" transform="rotate(-20 58 81)" />
        <ellipse cx="56" cy="68" rx="7" ry="5.5" fill="#e3ab42" />
      </g>
      <g style={shown(2)}>
        <path d="M72 56c8-8 19-3 18 7s-7 20-15 17-11-16-3-24z" fill="#86ad5c" />
        <path
          d="M76 60c5-3 10 0 9 6M74 70c4-2 8 0 8 5"
          stroke="#55803a"
          strokeWidth="2.5"
          fill="none"
          strokeLinecap="round"
        />
        <circle cx="80" cy="76" r="4.5" fill="#e2634a" />
      </g>
    </svg>
  );
}
