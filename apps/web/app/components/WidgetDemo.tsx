"use client";

import { useState, type CSSProperties } from "react";

import type { Dict } from "../i18n";
import { fill, type Lang } from "../i18n/langs";
import { Figure } from "./Figure";
import { numbers } from "./format";
import { Icon, type IconName } from "./Icon";

type Words = Dict["widgets"]["demo"];
/** Današnji odgovor: `null` dok nije upisan. */
type Answer = boolean | null;

// Isti dan kao na ekranu telefona: uneto 1.030 od 2.200 kcal i 84 od 160 g proteina.
const eatenNow = 1030;
const goal = 2200;
const left = goal - eatenNow;
const part = eatenNow / goal;
const proteinGoal = 160;
const proteinNow = 84;
const protein = `${proteinGoal - proteinNow} g`;
const slot = "17:30–20:30";

/** Tri mesta za iste vidžete. Odgovor za naviku je zajednički, kao kad vidžet stoji i na telefonu i na Mac-u. */
export function WidgetDemo({
  lang,
  t,
  exercise,
}: {
  lang: Lang;
  t: Dict["widgets"];
  exercise: string;
}) {
  const [drink, setDrink] = useState<Answer>(null);
  const [stretch, setStretch] = useState<Answer>(null);
  const habits = (
    <HabitsWidget
      t={t.demo}
      drink={drink}
      stretch={stretch}
      // Prazno, „nije", „jeste", pa opet prazno. Navika koja se održava ima samo „urađeno".
      onDrink={() =>
        setDrink(drink === null ? false : drink === false ? true : null)
      }
      onStretch={() => setStretch(stretch ? null : true)}
    />
  );

  return (
    <ul className="scenes">
      <li>
        <div className="scene">
          <div className="home-screen">
            <DayWidget lang={lang} t={t.demo} />
            <IntakeWidget lang={lang} t={t.demo} />
            {habits}
          </div>
        </div>
        <h3>{t.home[0]}</h3>
        <p>{t.home[1]}</p>
      </li>
      <li>
        <div className="scene">
          <LockScreen lang={lang} t={t.demo} />
        </div>
        <h3>{t.lock[0]}</h3>
        <p>{t.lock[1]}</p>
      </li>
      <li>
        <div className="scene">
          <div className="mac-screen">
            <div className="mac-bar" aria-hidden="true">
              <b>Finder</b>
              <span>9:41</span>
            </div>
            <DayWidget lang={lang} t={t.demo} />
            {habits}
            <TrainingWidget t={t.demo} exercise={exercise} />
          </div>
        </div>
        <h3>{t.mac[0]}</h3>
        <p>{t.mac[1]}</p>
      </li>
    </ul>
  );
}

const bar = (value: number) => (
  <span className="wg-bar" aria-hidden="true">
    <i style={{ width: `${value * 100}%` }} />
  </span>
);

function IntakeWidget({ lang, t }: { lang: Lang; t: Words }) {
  return (
    <div className="widget intake">
      <Icon name="flame" />
      <strong>{numbers(lang).fmt(left)}</strong>
      <span>{t.left}</span>
      {bar(part)}
      <b>
        <Icon name="egg" stroke={2.4} /> {protein}
      </b>
    </div>
  );
}

/** Vidžeti pored telefona na vrhu strane. Ukras: ceo deo je `inert`, pa dugmad ne rade. */
export function HeroWidgets({
  lang,
  t,
  exercise,
  eaten,
  protein,
}: {
  lang: Lang;
  t: Words;
  exercise: string;
  eaten: number;
  protein: number;
}) {
  const nothing = () => {};
  return (
    <div className="hero-widgets">
      <DayWidget lang={lang} t={t} eaten={eaten} hadProtein={protein} />
      <TrainingWidget t={t} exercise={exercise} />
      <HabitsWidget
        t={t}
        drink={false}
        stretch={null}
        onDrink={nothing}
        onStretch={nothing}
      />
    </div>
  );
}

function DayWidget({
  lang,
  t,
  eaten = eatenNow,
  hadProtein = proteinNow,
}: {
  lang: Lang;
  t: Words;
  eaten?: number;
  hadProtein?: number;
}) {
  return (
    <div className="widget wide">
      <div className="wg-row">
        <Icon name="flame" />
        <strong>{numbers(lang).fmt(goal - eaten)}</strong>
        <span>{t.left}</span>
        <b>
          <Icon name="egg" stroke={2.4} /> {proteinGoal - hadProtein} g
        </b>
      </div>
      {bar(eaten / goal)}
      <div className="wg-actions">
        <b>
          <Icon name="calendar" stroke={2.2} />
          <span className="sr-only">{t.free}</span> {slot}
        </b>
        <i>
          <Icon name="camera" />
        </i>
        <i>
          <Icon name="lift" />
        </i>
        <i className="wg-spark">
          <Icon name="spark" />
        </i>
      </div>
    </div>
  );
}

function TrainingWidget({ t, exercise }: { t: Words; exercise: string }) {
  return (
    <div className="widget workout">
      <div className="wg-top">
        <span>
          <Icon name="lift" />
          <span>
            <strong>2</strong> / 11
          </span>
        </span>
        <span className="wg-figure">
          <Figure name="squat" still />
        </span>
      </div>
      <span className="wg-parts" role="img" aria-label={t.sets}>
        {[0.5, 0, 0].map((value, i) => (
          <span key={i}>{bar(value)}</span>
        ))}
      </span>
      <b>{exercise}</b>
      <small>100 kg · 4 × 5</small>
    </div>
  );
}

function HabitsWidget({
  t,
  drink,
  stretch,
  onDrink,
  onStretch,
}: {
  t: Words;
  drink: Answer;
  stretch: Answer;
  onDrink: () => void;
  onStretch: () => void;
}) {
  // Četvrtak: tri dana su prošla, a današnji zavisi od odgovora.
  const week = ["ok", "ok", "ok", drink === null ? "" : "ok", "", "", ""];
  return (
    <div className="widget habits">
      <HabitRow icon="glass" tint="var(--butter)">
        <span className="wg-dots" aria-hidden="true">
          {week.map((mark, i) => (
            <i key={i} data-mark={mark} />
          ))}
        </span>
        <button
          type="button"
          data-state={drink === null ? "empty" : drink ? "yes" : "good"}
          aria-label={fill(
            drink === null ? t.unanswered : drink ? t.yes : t.no,
            t.drink
          )}
          onClick={onDrink}
        >
          <Icon name={drink ? "glass" : "check"} stroke={2.4} />
        </button>
      </HabitRow>
      <HabitRow icon="stretch" tint="var(--sage)">
        <span className="wg-steps" aria-hidden="true">
          {[0, 1, 2].map((i) => (
            <i key={i} data-on={i < (stretch ? 2 : 1)} />
          ))}
        </span>
        <button
          type="button"
          data-state={stretch ? "good" : "empty"}
          aria-label={fill(stretch ? t.kept : t.notYet, t.stretch)}
          onClick={onStretch}
        >
          <Icon name="check" stroke={2.4} />
        </button>
      </HabitRow>
      <HabitRow icon="bed" tint="var(--lilac)">
        <span className="wg-dots" aria-hidden="true">
          {["ok", "miss", "ok", "", "", "", ""].map((mark, i) => (
            <i key={i} data-mark={mark} />
          ))}
        </span>
        <b>
          <span className="sr-only">{t.bedtime} </span>23:20
        </b>
      </HabitRow>
    </div>
  );
}

function HabitRow({
  icon,
  tint,
  children,
}: {
  icon: IconName;
  tint: string;
  children: React.ReactNode;
}) {
  return (
    <div className="wg-habit" style={{ "--tint": tint } as CSSProperties}>
      <span>
        <Icon name={icon} stroke={2} />
      </span>
      {children}
    </div>
  );
}

function LockScreen({ lang, t }: { lang: Lang; t: Words }) {
  const kcal = numbers(lang).fmt(left);
  return (
    <div className="lock-screen">
      <span className="lock-line">
        <Icon name="flame" stroke={2.4} /> {kcal} kcal · {protein}
      </span>
      <strong className="lock-clock" aria-hidden="true">
        9:41
      </strong>
      <div className="lock-row">
        <span className="lock-ring" role="img" aria-label={`${kcal} ${t.left}`}>
          <svg viewBox="0 0 68 68" aria-hidden="true">
            <circle cx="34" cy="34" r="29" pathLength={100} />
            <circle
              cx="34"
              cy="34"
              r="29"
              pathLength={100}
              strokeDasharray={`${part * 75} 100`}
            />
          </svg>
          <b aria-hidden="true">{kcal}</b>
        </span>
        <span className="lock-block">
          <span>
            <Icon name="flame" stroke={2.4} /> <strong>{kcal}</strong> kcal
          </span>
          <b>
            <Icon name="egg" stroke={2.4} /> {protein}
          </b>
        </span>
      </div>
    </div>
  );
}
