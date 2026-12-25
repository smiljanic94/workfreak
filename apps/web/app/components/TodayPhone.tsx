"use client";

import { useState, type CSSProperties } from "react";

import { dec } from "./format";
import { Icon, type IconName } from "./Icon";
import { KcalBar } from "./KcalBar";

type Detail = {
  title: string;
  icon: IconName;
  tint: string;
  value: string;
  chip: string;
  week: number[];
  show: (v: number) => string;
  floor?: number;
  stats: [string, string][];
  note: string;
};

const thousands = (v: number) => dec(v / 1000);
const days = ["P", "S", "N", "P", "U", "S", "Č"];

// Brojevi su izmišljeni, ali se međusobno slažu: proseci i zbirovi su izračunati iz nedelje.
const details = {
  kcal: {
    title: "Kalorije",
    icon: "flame",
    tint: "var(--peach)",
    value: "1.030",
    chip: "ostaje 1.170",
    week: [2150, 2280, 2090, 2500, 2210, 2180, 1030],
    show: thousands,
    stats: [
      ["Prosek 6 dana", "2.235"],
      ["Cilj", "2.200"],
      ["U cilju", "3 od 6"],
    ],
    note: "Prosek je 35 kcal iznad cilja. Večera po planu to rešava.",
  },
  protein: {
    title: "Proteini",
    icon: "egg",
    tint: "var(--peach)",
    value: "84 g",
    chip: "fali 76 g",
    week: [148, 136, 157, 128, 152, 161, 84],
    show: String,
    stats: [
      ["Prosek 6 dana", "147 g"],
      ["Cilj", "160 g"],
      ["Iznad 150 g", "3 od 6"],
    ],
    note: "Ručak i večera sa po 38 g zatvaraju dan.",
  },
  steps: {
    title: "Koraci",
    icon: "steps",
    tint: "var(--peach)",
    value: "6.420",
    chip: "cilj 7.000",
    week: [5200, 7400, 6100, 8300, 4900, 7100, 6420],
    show: thousands,
    stats: [
      ["Prosek", "6.489"],
      ["Dana sa ciljem", "3 od 7"],
      ["Fali danas", "580"],
    ],
    note: "Šest minuta hoda zatvara dan.",
  },
  weight: {
    title: "Težina",
    icon: "scale",
    tint: "var(--sky)",
    value: "84,6 kg",
    chip: "−0,7 kg za 7 dana",
    week: [85.3, 85.2, 85.4, 85.1, 84.9, 84.8, 84.6],
    show: (v) => dec(v),
    floor: 84,
    stats: [
      ["Prosek 7 dana", "85,0"],
      ["Cilj", "80,0"],
      ["Start", "86,0"],
    ],
    note: "Gledaj prosek, ne jedan dan. Prosek pada, pa plan ostaje isti.",
  },
  pulse: {
    title: "Puls u mirovanju",
    icon: "heart",
    tint: "var(--peach)",
    value: "62",
    chip: "prosek 64",
    week: [64, 63, 63, 68, 64, 63, 62],
    show: String,
    floor: 54,
    stats: [
      ["Prosek 7 dana", "64"],
      ["Najviše", "68"],
      ["Najniže", "62"],
    ],
    note: "Skok na 68 došao je posle noći od 6,2 sata sna.",
  },
  sleep: {
    title: "San",
    icon: "moon",
    tint: "var(--sage)",
    value: "7,6 h",
    chip: "prosek 7,1 h",
    week: [6.9, 7.4, 6.2, 7.8, 7.1, 6.8, 7.6],
    show: (v) => dec(v),
    floor: 5,
    stats: [
      ["Uspavljivanje", "23:40"],
      ["Buđenje", "07:40"],
      ["Ispod 6,5 h", "1 noć"],
    ],
    note: "Jedna kratka noć ove nedelje. Večeras ekrani u 23:00.",
  },
  walk: {
    title: "Šetnja pre posla",
    icon: "walk",
    tint: "var(--butter)",
    value: "2.900",
    chip: "5 od 7 dana",
    week: [3100, 0, 2600, 2900, 0, 3300, 2900],
    show: (v) => (v ? thousands(v) : ""),
    stats: [
      ["Niz", "2 dana"],
      ["Prosek", "2.960"],
      ["Računa se", "pre 10:00"],
    ],
    note: "Najsigurniji deo dana: ne zavisi od sastanaka.",
  },
} satisfies Record<string, Detail>;

type Key = keyof typeof details;

const tiles: { key: Key; value: string; bg: string }[] = [
  { key: "weight", value: "84,6", bg: "var(--sky)" },
  { key: "pulse", value: "62", bg: "#fff" },
  { key: "sleep", value: "7,6 h", bg: "var(--sage)" },
  { key: "walk", value: "da", bg: "var(--butter)" },
];

const meals = [
  {
    name: "Ćuretina, krompir i salata",
    kcal: 610,
    protein: 52,
    why: "Fali ti još 76 g proteina. Ovo pokriva dve trećine.",
  },
  {
    name: "Omlet sa sirom i hlebom",
    kcal: 520,
    protein: 38,
    why: "Gotovo za deset minuta, a za veče ostaje 650 kcal.",
  },
  {
    name: "Piletina i pirinač",
    kcal: 640,
    protein: 55,
    why: "Najviše proteina od onoga što inače jedeš.",
  },
];

export function TodayPhone() {
  const [open, setOpen] = useState<Key | null>("weight");
  const [index, setIndex] = useState(0);
  const detail: Detail | null = open ? details[open] : null;
  const meal = meals[index % meals.length];
  const toggle = (key: Key) => () => setOpen(open === key ? null : key);

  return (
    <div className="device">
      <div
        className="phone"
        role="group"
        aria-label="Ekran Danas iz aplikacije, sa primerom podataka"
      >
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
              <Icon name="home" size={17} stroke={2.2} /> Danas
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
              <strong>1.030</strong>
              <span>/ 2.200</span>
              <span className="sr-only">kcal, prikaži nedelju</span>
            </button>
            <KcalBar eaten={1030} goal={2200} />
            <div className="today-pair">
              <button
                type="button"
                aria-pressed={open === "protein"}
                onClick={toggle("protein")}
              >
                <Icon name="egg" size={20} />
                <strong>84</strong> <span>/ 160 g</span>
                <span className="sr-only">proteina, prikaži nedelju</span>
              </button>
              <button
                type="button"
                aria-pressed={open === "steps"}
                onClick={toggle("steps")}
              >
                <Icon name="steps" size={20} />
                <strong>6.420</strong> <span>/ 7.000</span>
                <span className="sr-only">koraka, prikaži nedelju</span>
              </button>
            </div>
          </div>

          <div className="today-tiles">
            {tiles.map((t) => (
              <button
                key={t.key}
                type="button"
                style={{ background: t.bg }}
                aria-pressed={open === t.key}
                onClick={toggle(t.key)}
              >
                <Icon name={details[t.key].icon} />
                <strong>{t.value}</strong>
                <span className="sr-only">
                  {details[t.key].title}, prikaži nedelju
                </span>
              </button>
            ))}
          </div>

          <div className="today-panel" aria-live="polite">
            {detail ? (
              <section
                className="detail"
                key={open}
                aria-label={`${detail.title}, detalji`}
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
                    aria-label="Zatvori detalje"
                    onClick={() => setOpen(null)}
                  >
                    <Icon name="close" size={18} stroke={2.4} />
                  </button>
                </div>
                <div className="detail-value">
                  <strong>{detail.value}</strong>
                  <span style={{ background: detail.tint }}>{detail.chip}</span>
                </div>
                <WeekBars detail={detail} />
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
              <section className="suggestion" aria-label="Predlog asistenta">
                <div className="suggestion-head">
                  <Icon name="spark" size={17} stroke={2.4} />
                  <span>Predlog za ručak</span>
                  <button
                    type="button"
                    aria-label="Drugi predlog"
                    onClick={() => setIndex(index + 1)}
                  >
                    <Icon name="refresh" size={19} stroke={2.2} />
                  </button>
                </div>
                <strong>{meal.name}</strong>
                <span className="suggestion-meta">
                  {meal.kcal} kcal · {meal.protein} g proteina
                </span>
                <p>{meal.why}</p>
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

function WeekBars({ detail }: { detail: Detail }) {
  const floor = detail.floor ?? 0;
  const span = Math.max(...detail.week) - floor;
  const label = detail.week
    .map((v, i) => `${days[i]} ${detail.show(v) || "0"}`)
    .join(", ");
  return (
    <div className="week" role="img" aria-label={`Poslednjih 7 dana: ${label}`}>
      {detail.week.map((v, i) => (
        <span key={i} data-today={i === 6}>
          <span className="week-bar">
            <small>{detail.show(v)}</small>
            <i
              style={
                {
                  "--part": v ? Math.max(0.08, (v - floor) / span) : 0,
                  background: i === 6 ? undefined : detail.tint,
                } as CSSProperties
              }
            />
          </span>
          <b>{days[i]}</b>
        </span>
      ))}
    </div>
  );
}
