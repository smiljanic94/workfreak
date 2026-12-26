import type { CSSProperties } from "react";

import type { Dict } from "../i18n";

const start = 8 * 60;
const end = 23 * 60;
const minutes = (time: string) => {
  const [h, m] = time.split(":").map(Number);
  return h * 60 + m;
};

const events = [
  { from: "08:30", to: "10:00", title: "team" },
  { from: "12:00", to: "13:30", title: "client" },
  { from: "16:00", to: "17:30", title: "planning" },
  { from: "20:30", to: "22:30", title: "dinner" },
] as const;

// Kao u aplikaciji, kraće od 45 minuta se ne računa kao slobodno.
const free = [
  { from: "10:00", to: "12:00", title: "2 h" },
  { from: "13:30", to: "16:00", title: "2 h 30 min" },
  { from: "17:30", to: "20:30", title: "3 h" },
];

const place = (from: string, to: string) =>
  ({
    "--at": `${((minutes(from) - start) / (end - start)) * 100}%`,
    "--len": `${((minutes(to) - minutes(from)) / (end - start)) * 100}%`,
  }) as CSSProperties;

/** Isti dan dvaput: šta vidi korisnik i šta od kalendara dobija asistent. */
export function DayTimeline({ t }: { t: Dict["schedule"]["demo"] }) {
  return (
    <div className="timeline">
      <div className="lane">
        <h3>{t.you}</h3>
        <ul className="track">
          {events.map((e) => (
            <li key={e.from} className="event" style={place(e.from, e.to)}>
              <strong>{t[e.title]}</strong>
              <span>
                {e.from}–{e.to}
              </span>
            </li>
          ))}
          {free.map((f) => (
            <li key={f.from} className="free" style={place(f.from, f.to)}>
              <strong>{t.free}</strong>
              <span>{f.title}</span>
            </li>
          ))}
        </ul>
      </div>
      <div className="lane">
        <h3>{t.assistant}</h3>
        <ul className="track slim">
          {events.map((e) => (
            <li key={e.from} className="busy" style={place(e.from, e.to)}>
              <span>
                {e.from}–{e.to}
              </span>
            </li>
          ))}
        </ul>
      </div>
      <div className="hours" aria-hidden="true">
        {[8, 11, 14, 17, 20, 23].map((h) => (
          <span key={h}>{String(h).padStart(2, "0")}</span>
        ))}
      </div>
    </div>
  );
}
