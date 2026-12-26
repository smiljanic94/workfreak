"use client";

import { useState, type CSSProperties } from "react";

import type { Dict } from "../i18n";
import { fill, type Lang } from "../i18n/langs";
import { numbers } from "./format";
import { Icon, type IconName } from "./Icon";
import { KcalBar } from "./KcalBar";

type Key = keyof Dict["today"]["details"];

/** Izgled i podaci po danima. Tekst, zbirovi i proseci su u prevodima i slažu se sa ovom nedeljom. */
type Detail = {
  icon: IconName;
  tint: string;
  week: number[];
  /** Kako se piše broj iznad stubića: ceo, sa decimalom ili u hiljadama. */
  unit: "whole" | "tenth" | "thousand";
  floor?: number;
};

const details: Record<Key, Detail> = {
  kcal: {
    icon: "flame",
    tint: "var(--peach)",
    week: [2150, 2280, 2090, 2500, 2210, 2180, 1030],
    unit: "thousand",
  },
  protein: {
    icon: "egg",
    tint: "var(--peach)",
    week: [148, 136, 157, 128, 152, 161, 84],
    unit: "whole",
  },
  steps: {
    icon: "steps",
    tint: "var(--peach)",
    week: [5200, 7400, 6100, 8300, 4900, 7100, 6420],
    unit: "thousand",
  },
  weight: {
    icon: "scale",
    tint: "var(--sky)",
    week: [85.3, 85.2, 85.4, 85.1, 84.9, 84.8, 84.6],
    unit: "tenth",
    floor: 84,
  },
  pulse: {
    icon: "heart",
    tint: "var(--peach)",
    week: [64, 63, 63, 68, 64, 63, 62],
    unit: "whole",
    floor: 54,
  },
  sleep: {
    icon: "moon",
    tint: "var(--sage)",
    week: [6.9, 7.4, 6.2, 7.8, 7.1, 6.8, 7.6],
    unit: "tenth",
    floor: 5,
  },
  walk: {
    icon: "walk",
    tint: "var(--butter)",
    week: [3100, 0, 2600, 2900, 0, 3300, 2900],
    unit: "thousand",
  },
};

const tiles: { key: Key; bg: string }[] = [
  { key: "weight", bg: "var(--sky)" },
  { key: "pulse", bg: "#fff" },
  { key: "sleep", bg: "var(--sage)" },
  { key: "walk", bg: "var(--butter)" },
];

const meals = [
  { key: "turkey", kcal: 610, protein: 52 },
  { key: "omelet", kcal: 520, protein: 38 },
  { key: "chicken", kcal: 640, protein: 55 },
] as const;

export function TodayPhone({ lang, t }: { lang: Lang; t: Dict["today"] }) {
  const { fmt, dec } = numbers(lang);
  const [open, setOpen] = useState<Key | null>("weight");
  const [index, setIndex] = useState(0);
  const detail = open ? { ...details[open], ...t.details[open] } : null;
  const tileValue: Partial<Record<Key, string>> = {
    weight: dec(84.6),
    walk: t.yes,
  };
  const meal = meals[index % meals.length];
  const toggle = (key: Key) => () => setOpen(open === key ? null : key);

  return (
    <div className="device">
      <div className="phone" role="group" aria-label={t.label}>
        <div className="phone-page">
          <div className="phone-status" aria-hidden="true">
            <span>9:41</span>
            <i />
            <svg width="62" height="14" viewBox="0 0 62 14" fill="currentColor">
              <rect y="8" width="3.4" height="5" rx="1" />
              <rect x="5" y="5.5" width="3.4" height="7.5" rx="1" />
              <rect x="10" y="3" width="3.4" height="10" rx="1" />
              <rect x="15" y=".5" width="3.4" height="12.5" rx="1" />
              <rect
                x="32.5"
                y="1"
                width="25"
                height="11.5"
                rx="3.6"
                fill="none"
                stroke="currentColor"
                opacity=".45"
              />
              <rect x="34.5" y="3" width="19" height="7.5" rx="2" />
              <rect
                x="59"
                y="5"
                width="1.6"
                height="3.6"
                rx=".8"
                opacity=".5"
              />
            </svg>
          </div>
          <div className="phone-head">
            <span className="phone-title">
              <Icon name="home" size={17} stroke={2.2} /> {t.title}
            </span>
            <span className="avatar" aria-hidden="true">
              MJ
            </span>
          </div>

          <div className="today-card">
            <button
              type="button"
              className="today-kcal"
              aria-pressed={open === "kcal"}
              onClick={toggle("kcal")}
            >
              <Icon name="flame" size={32} />
              <strong>{fmt(1030)}</strong>
              <span>/ {fmt(2200)}</span>
              <span className="sr-only">{t.kcalWeek}</span>
            </button>
            <KcalBar
              eaten={1030}
              goal={2200}
              label={fill(t.eaten, fmt(1030), fmt(2200))}
            />
            <div className="today-pair">
              <button
                type="button"
                aria-pressed={open === "protein"}
                onClick={toggle("protein")}
              >
                <Icon name="egg" size={20} />
                <strong>84</strong> <span>/ 160 g</span>
                <span className="sr-only">{t.proteinWeek}</span>
              </button>
              <button
                type="button"
                aria-pressed={open === "steps"}
                onClick={toggle("steps")}
              >
                <Icon name="steps" size={20} />
                <strong>{fmt(6420)}</strong> <span>/ {fmt(7000)}</span>
                <span className="sr-only">{t.stepsWeek}</span>
              </button>
            </div>
          </div>

          <div className="today-tiles">
            {tiles.map((tile) => (
              <button
                key={tile.key}
                type="button"
                style={{ background: tile.bg }}
                aria-pressed={open === tile.key}
                onClick={toggle(tile.key)}
              >
                <Icon name={details[tile.key].icon} />
                <strong>
                  {tileValue[tile.key] ?? t.details[tile.key].value}
                </strong>
                <span className="sr-only">
                  {fill(t.showWeek, t.details[tile.key].title)}
                </span>
              </button>
            ))}
          </div>

          <div className="today-panel" aria-live="polite">
            {detail ? (
              <section
                className="detail"
                key={open}
                aria-label={fill(t.detail, detail.title)}
              >
                <div className="detail-head">
                  <span
                    className="detail-icon"
                    style={{ background: detail.tint }}
                  >
                    <Icon name={detail.icon} size={19} />
                  </span>
                  <strong>{detail.title}</strong>
                  <button
                    type="button"
                    className="round"
                    aria-label={t.close}
                    onClick={() => setOpen(null)}
                  >
                    <Icon name="close" size={18} stroke={2.4} />
                  </button>
                </div>
                <div className="detail-value">
                  <strong>{detail.value}</strong>
                  <span style={{ background: detail.tint }}>{detail.chip}</span>
                </div>
                <WeekBars lang={lang} t={t} detail={detail} />
                <dl className="detail-stats">
                  {detail.stats.map(([label, value]) => (
                    <div key={label}>
                      <dt>{label}</dt>
                      <dd>{value}</dd>
                    </div>
                  ))}
                </dl>
                <p>{detail.note}</p>
              </section>
            ) : (
              <section className="suggestion" aria-label={t.suggestion}>
                <div className="suggestion-head">
                  <Icon name="spark" size={17} stroke={2.4} />
                  <span>{t.lunch}</span>
                  <button
                    type="button"
                    aria-label={t.another}
                    onClick={() => setIndex(index + 1)}
                  >
                    <Icon name="refresh" size={19} stroke={2.2} />
                  </button>
                </div>
                <strong>{t.meals[meal.key].name}</strong>
                <span className="suggestion-meta">
                  {fill(t.meta, meal.kcal, meal.protein)}
                </span>
                <p>{t.meals[meal.key].why}</p>
              </section>
            )}
          </div>
        </div>

        <div className="phone-bar" aria-hidden="true">
          <span data-on="true">
            <Icon name="home" />
          </span>
          <span>
            <Icon name="calendar" />
          </span>
          <span>
            <Icon name="meal" />
          </span>
          <span>
            <Icon name="lift" />
          </span>
          <span className="phone-mic">
            <Icon name="mic" size={25} stroke={2.2} />
          </span>
        </div>
      </div>
    </div>
  );
}

function WeekBars({
  lang,
  t,
  detail,
}: {
  lang: Lang;
  t: Dict["today"];
  detail: Detail;
}) {
  const { dec } = numbers(lang);
  // Dan bez šetnje ostaje bez broja.
  const show = (v: number) =>
    detail.unit === "whole"
      ? String(v)
      : detail.unit === "tenth"
        ? dec(v)
        : v
          ? dec(v / 1000)
          : "";
  const floor = detail.floor ?? 0;
  const span = Math.max(...detail.week) - floor;
  const label = detail.week
    .map((v, i) => `${t.days[i]} ${show(v) || "0"}`)
    .join(", ");
  return (
    <div className="week" role="img" aria-label={fill(t.lastWeek, label)}>
      {detail.week.map((v, i) => (
        <span key={i} data-today={i === 6}>
          <span className="week-bar">
            <small>{show(v)}</small>
            <i
              style={
                {
                  "--part": v ? Math.max(0.08, (v - floor) / span) : 0,
                  background: i === 6 ? undefined : detail.tint,
                } as CSSProperties
              }
            />
          </span>
          <b>{t.days[i]}</b>
        </span>
      ))}
    </div>
  );
}
