"use client";

import { useEffect, useState, type CSSProperties, type ReactNode } from "react";

import type { Dict } from "../i18n";
import { fill } from "../i18n/langs";
import { Figure } from "./Figure";
import type { FigureName } from "./figures";
import { Icon } from "./Icon";

type Words = Dict["watch"]["demo"];
type Exercise = {
  figure: "squat" | "rdl" | "bulgarian";
  load: string;
  reps: string;
  sets: number;
  /** Pauza u sekundama, po zahtevnosti vežbe kao u SetView.swift. */
  rest: number;
};

// Isti trening kao u primeru iznad, posle dve serije čučnja.
const list: Exercise[] = [
  { figure: "squat", load: "100 kg", reps: "5", sets: 4, rest: 150 },
  { figure: "rdl", load: "90 kg", reps: "6–8", sets: 4, rest: 150 },
  { figure: "bulgarian", load: "2 × 16 kg", reps: "8", sets: 3, rest: 105 },
];
const total = list.reduce((sum, e) => sum + e.sets, 0);

/** Vežba na redu posle `done` serija i koliko je njenih serija urađeno. */
function at(done: number) {
  let left = done;
  for (const exercise of list) {
    if (left < exercise.sets) return { exercise, done: left };
    left -= exercise.sets;
  }
  return null;
}

const clock = (s: number) =>
  `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;

/** Tri ekrana sata nad istim treningom: kvačica upisuje seriju, pokreće pauzu i menja pregled. */
export function WatchDemo({
  t,
  names,
  screens,
}: {
  t: Words;
  names: Record<FigureName, string>;
  screens: Dict["watch"]["screens"];
}) {
  const [done, setDone] = useState(2);
  const [rest, setRest] = useState({ left: 92, of: 150 });
  // Pauza stoji dok se ne upiše prva serija, da se strana ne pomera sama.
  const [running, setRunning] = useState(false);
  const last = at(done - 1)?.exercise ?? list[0];

  useEffect(() => {
    if (!running) return;
    const timer = setInterval(
      () => setRest((r) => ({ ...r, left: Math.max(0, r.left - 1) })),
      1000
    );
    return () => clearInterval(timer);
  }, [running]);

  const complete = () => {
    const now = at(done)?.exercise;
    if (!now) return;
    setDone(done + 1);
    // Posle poslednje serije celog treninga pauze nema.
    setRest({ left: done + 1 < total ? now.rest : 0, of: now.rest });
    setRunning(true);
  };

  const views = [
    <SetScreen
      key="set"
      t={t}
      names={names}
      done={done}
      onDone={complete}
      onUndo={() => setDone(Math.max(0, done - 1))}
    />,
    <Screen key="rest">
      <div className="w-top">
        <span className="w-time small">
          <Icon name="pause" stroke={3.4} /> 18:42
        </span>
        <Pulse />
      </div>
      <div
        className="w-ring"
        role="img"
        aria-label={fill(t.restLeft, clock(rest.left))}
      >
        <svg viewBox="0 0 100 100" aria-hidden="true">
          <circle cx="50" cy="50" r="44" />
          <circle
            cx="50"
            cy="50"
            r="44"
            pathLength={100}
            strokeDasharray={`${(rest.left / rest.of) * 100} 100`}
            data-empty={rest.left === 0}
          />
        </svg>
        <strong>{clock(rest.left)}</strong>
      </div>
      <div className="w-buttons">
        <span className="w-note">
          <Icon name="check" stroke={3} /> {last.load} × {last.reps}
        </span>
        <button
          type="button"
          className="w-skip"
          aria-label={t.skip}
          onClick={() => setRest({ ...rest, left: 0 })}
        >
          <Icon name="skip" stroke={2.8} />
        </button>
      </div>
    </Screen>,
    <Screen key="sum">
      <div className="w-top">
        <span className="w-time big">18:42</span>
        <span className="w-type">{t.type}</span>
      </div>
      <dl className="w-rows">
        <Row icon="heart" tint="var(--peach)" label={t.pulse}>
          128 <small>{t.bpm}</small>
        </Row>
        <Row icon="flame" tint="var(--butter)" label={t.energy}>
          96 <small>kcal</small>
        </Row>
        <Row icon="check" tint="var(--sage)" label={t.sets}>
          {done} / {total}
        </Row>
      </dl>
    </Screen>,
  ];

  return (
    <ul className="watches">
      {screens.map(([title, text], i) => (
        <li key={title}>
          <div className="watch">{views[i]}</div>
          <h3>{title}</h3>
          <p>{text}</p>
        </li>
      ))}
    </ul>
  );
}

function SetScreen({
  t,
  names,
  done,
  onDone,
  onUndo,
}: {
  t: Words;
  names: Record<FigureName, string>;
  done: number;
  onDone: () => void;
  onUndo: () => void;
}) {
  const now = at(done);
  return (
    <Screen>
      <div className="w-top">
        <span className="w-time">18:42</span>
        <Pulse />
      </div>
      {now ? (
        <SetCard t={t} names={names} now={now} />
      ) : (
        <div className="w-finished" aria-live="polite">
          <Icon name="check" stroke={3} />
          <strong>
            {total} / {total}
          </strong>
        </div>
      )}
      <div className="w-buttons">
        <button
          type="button"
          className="w-undo"
          aria-label={t.undo}
          disabled={done === 0}
          onClick={onUndo}
        >
          <Icon name="undo" stroke={2.8} />
        </button>
        <button
          type="button"
          className="w-check"
          aria-label={t.done}
          disabled={!now}
          onClick={onDone}
        >
          <Icon name="check" stroke={3.2} />
        </button>
      </div>
    </Screen>
  );
}

function SetCard({
  t,
  names,
  now,
}: {
  t: Words;
  names: Record<FigureName, string>;
  now: { exercise: Exercise; done: number };
}) {
  const { exercise, done } = now;
  return (
    <div className="w-card" aria-live="polite">
      <Figure name={exercise.figure} />
      <strong className="w-name">{names[exercise.figure]}</strong>
      <span
        className="w-dots"
        role="img"
        aria-label={fill(t.progress, done + 1, exercise.sets)}
      >
        {Array.from({ length: exercise.sets }, (_, i) => (
          <i
            key={i}
            data-state={i < done ? "done" : i === done ? "next" : ""}
          />
        ))}
      </span>
      <strong className="w-load">{exercise.load}</strong>
      <strong className="w-reps">× {exercise.reps}</strong>
    </div>
  );
}

/** Sat sa jednim ekranom, ukras pored telefona na vrhu strane. */
export function HeroWatch({
  names,
  t,
}: {
  names: Record<FigureName, string>;
  t: Words;
}) {
  return (
    <div className="hero-watch" aria-hidden="true">
      <div className="watch">
        <Screen>
          <div className="w-top">
            <span className="w-time">18:42</span>
            <Pulse />
          </div>
          <SetCard t={t} names={names} now={{ exercise: list[0], done: 2 }} />
          <div className="w-buttons">
            <span className="w-undo">
              <Icon name="undo" stroke={2.8} />
            </span>
            <span className="w-check">
              <Icon name="check" stroke={3.2} />
            </span>
          </div>
        </Screen>
      </div>
    </div>
  );
}

function Screen({ children }: { children: ReactNode }) {
  return <div className="w-screen">{children}</div>;
}

function Pulse() {
  return (
    <span className="w-pulse">
      <Icon name="heart" stroke={2.8} /> 128
    </span>
  );
}

function Row({
  icon,
  tint,
  label,
  children,
}: {
  icon: "heart" | "flame" | "check";
  tint: string;
  label: string;
  children: ReactNode;
}) {
  return (
    <div>
      <dt style={{ "--tint": tint } as CSSProperties}>
        <Icon name={icon} stroke={2.6} />
        <span className="sr-only">{label}</span>
      </dt>
      <dd>{children}</dd>
    </div>
  );
}
