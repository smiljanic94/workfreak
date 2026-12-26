"use client";

import { useEffect, useRef, useState } from "react";

import type { Dict } from "../i18n";
import { fill, type Lang } from "../i18n/langs";
import { figures, type FigureName } from "./figures";
import { Icon } from "./Icon";

type Words = Dict["training"]["demo"];
type Exercise = {
  /** Naziv vežbe u prevodima je pod istim imenom kao figura. */
  figure: FigureName;
  plan: string;
  load: string;
  sets: number;
  gear: "rack" | "barbell" | "hexbar" | "bench" | "dumbbells";
};
type Slot = {
  options: [Exercise, Exercise];
  why: "whySquat" | "whyDeadlift" | "whyLunge";
};

// Vežbe, zamene i razlozi su iz plana „Donji deo" u aplikaciji.
const slots: Slot[] = [
  {
    options: [
      { figure: "squat", plan: "4 × 5", load: "100 kg", sets: 4, gear: "rack" },
      {
        figure: "frontsquat",
        plan: "4 × 8",
        load: "70 kg",
        sets: 4,
        gear: "rack",
      },
    ],
    why: "whySquat",
  },
  {
    options: [
      {
        figure: "rdl",
        plan: "4 × 6–8",
        load: "90 kg",
        sets: 4,
        gear: "barbell",
      },
      {
        figure: "trapbar",
        plan: "4 × 5",
        load: "120 kg",
        sets: 4,
        gear: "hexbar",
      },
    ],
    why: "whyDeadlift",
  },
  {
    options: [
      {
        figure: "bulgarian",
        plan: "3 × 8",
        load: "2 × 16 kg",
        sets: 3,
        gear: "bench",
      },
      {
        figure: "lunge",
        plan: "3 × 12",
        load: "2 × 14 kg",
        sets: 3,
        gear: "dumbbells",
      },
    ],
    why: "whyLunge",
  },
];

export function TrainingDemo({ lang, t }: { lang: Lang; t: Words }) {
  const [active, setActive] = useState(0);
  const [swapped, setSwapped] = useState([false, false, false]);
  const [done, setDone] = useState([2, 0, 0]);
  const slot = slots[active];
  const isSwapped = swapped[active];
  const exercise = slot.options[isSwapped ? 1 : 0];
  const swapName = t[slot.options[1].figure];
  const update = <T,>(list: T[], value: T) =>
    list.map((old, i) => (i === active ? value : old));

  return (
    <div className="training">
      <div className="stage">
        <Figure
          name={exercise.figure}
          label={fill(t.animation, t[exercise.figure])}
        />
        <strong>{t[exercise.figure]}</strong>
        <span>{t[exercise.gear]}</span>
      </div>

      <div className="training-side">
        <div className="training-tabs" role="group" aria-label={t.exercises}>
          {slots.map((s, i) => {
            const e = s.options[swapped[i] ? 1 : 0];
            return (
              <button
                key={i}
                type="button"
                aria-pressed={i === active}
                onClick={() => setActive(i)}
              >
                <strong>{t[e.figure]}</strong>
                <span>{fill(t.progress, done[i], e.sets)}</span>
              </button>
            );
          })}
        </div>

        <div className="training-card">
          <div aria-live="polite">
            <strong className="big">
              {exercise.plan} · {exercise.load}
            </strong>
            <span className="muted">{t.plan}</span>
          </div>
          <div className="sets" role="group" aria-label={t.sets}>
            {Array.from({ length: exercise.sets }, (_, i) => {
              const on = i < done[active];
              return (
                <button
                  key={i}
                  type="button"
                  aria-pressed={on}
                  aria-label={fill(t.set, i + 1)}
                  onClick={() =>
                    setDone(
                      update(done, on && i === done[active] - 1 ? i : i + 1)
                    )
                  }
                >
                  {on ? <Icon name="check" size={20} stroke={2.6} /> : i + 1}
                </button>
              );
            })}
          </div>
          <button
            type="button"
            className="swap"
            onClick={() => setSwapped(update(swapped, !isSwapped))}
          >
            <Icon name="swap" size={20} stroke={2.2} />
            {isSwapped ? t.restore : t.busy}
          </button>
          <p className="swap-why">
            {isSwapped
              ? t[slot.why]
              : fill(
                  t.swap,
                  // Nemačke imenice i usred rečenice imaju veliko slovo.
                  lang === "de" ? swapName : swapName.toLowerCase(),
                  t[slot.options[1].gear]
                )}
          </p>
        </div>
      </div>
    </div>
  );
}

/** Animirana figura. Uz „Reduce Motion" stoji, jer CSS ne može da zaustavi SMIL. */
function Figure({ name, label }: { name: FigureName; label: string }) {
  const ref = useRef<SVGSVGElement>(null);

  useEffect(() => {
    const query = window.matchMedia("(prefers-reduced-motion: reduce)");
    const apply = () => {
      if (query.matches) ref.current?.pauseAnimations();
      else ref.current?.unpauseAnimations();
    };
    apply();
    query.addEventListener("change", apply);
    return () => query.removeEventListener("change", apply);
  }, [name]);

  return (
    <svg
      key={name}
      ref={ref}
      className="figure"
      viewBox="30 28 140 138"
      role="img"
      aria-label={label}
      dangerouslySetInnerHTML={{ __html: figures[name] }}
    />
  );
}
